/* agwindow.c: windows for AnsiGlk.

   Implements the Glk window tree (pair, blank, text buffer and text grid
   windows), styles and style hints, the Gargoyle colour extension, and
   rendering of every window into the screen framebuffer. Text buffers
   word-wrap at render time, keep a scrollback, and page long output with
   a MORE marker. Line input is edited in place, with history.
*/

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "glk.h"
#include "ansiglk.h"

window_t *gli_rootwin = NULL;
static window_t *winlist = NULL;
unsigned long gli_reqcounter = 0;

#define MAXLINES (5000)
#define TRIMLINES (1000)

/* ---- Style hints ---- */

/* Index 0: text buffers, 1: text grids. */
static glsi32 hintval[2][style_NUMSTYLES][stylehint_NUMHINTS];
static char hintset[2][style_NUMSTYLES][stylehint_NUMHINTS];

static const int default_attr[style_NUMSTYLES] = {
    0,              /* Normal */
    ATTR_ITALIC,    /* Emphasized */
    0,              /* Preformatted */
    ATTR_BOLD,      /* Header */
    ATTR_BOLD,      /* Subheader */
    ATTR_BOLD,      /* Alert */
    ATTR_ITALIC,    /* Note */
    0,              /* BlockQuote */
    ATTR_BOLD,      /* Input */
    0,              /* User1 */
    0,              /* User2 */
};

static void resolve_styles(window_t *win)
{
    int t = (win->type == wintype_TextGrid) ? 1 : 0;
    int s;
    for (s = 0; s < style_NUMSTYLES; s++) {
        styleres_t *r = &win->styles[s];
        r->fg = COL_DEFAULT;
        r->bg = COL_DEFAULT;
        r->attr = default_attr[s];
        if (hintset[t][s][stylehint_Weight]) {
            if (hintval[t][s][stylehint_Weight] > 0)
                r->attr |= ATTR_BOLD;
            else
                r->attr &= ~ATTR_BOLD;
        }
        if (hintset[t][s][stylehint_Oblique]) {
            if (hintval[t][s][stylehint_Oblique])
                r->attr |= ATTR_ITALIC;
            else
                r->attr &= ~ATTR_ITALIC;
        }
        if (hintset[t][s][stylehint_TextColor]) {
            r->fg = hintval[t][s][stylehint_TextColor] & 0xFFFFFF;
        }
        if (hintset[t][s][stylehint_BackColor]) {
            r->bg = hintval[t][s][stylehint_BackColor] & 0xFFFFFF;
        }
        if (hintset[t][s][stylehint_ReverseColor]
            && hintval[t][s][stylehint_ReverseColor])
            r->attr |= ATTR_REVERSE;
    }
}

void glk_stylehint_set(glui32 wintype, glui32 styl, glui32 hint, glsi32 val)
{
    if (styl >= style_NUMSTYLES || hint >= stylehint_NUMHINTS)
        return;
    if (wintype == wintype_AllTypes || wintype == wintype_TextBuffer) {
        hintval[0][styl][hint] = val;
        hintset[0][styl][hint] = TRUE;
    }
    if (wintype == wintype_AllTypes || wintype == wintype_TextGrid) {
        hintval[1][styl][hint] = val;
        hintset[1][styl][hint] = TRUE;
    }
}

void glk_stylehint_clear(glui32 wintype, glui32 styl, glui32 hint)
{
    if (styl >= style_NUMSTYLES || hint >= stylehint_NUMHINTS)
        return;
    if (wintype == wintype_AllTypes || wintype == wintype_TextBuffer)
        hintset[0][styl][hint] = FALSE;
    if (wintype == wintype_AllTypes || wintype == wintype_TextGrid)
        hintset[1][styl][hint] = FALSE;
}

glui32 glk_style_distinguish(winid_t win, glui32 styl1, glui32 styl2)
{
    styleres_t *a, *b;
    if (!win || styl1 >= style_NUMSTYLES || styl2 >= style_NUMSTYLES)
        return FALSE;
    if (win->type != wintype_TextBuffer && win->type != wintype_TextGrid)
        return FALSE;
    a = &win->styles[styl1];
    b = &win->styles[styl2];
    return (a->fg != b->fg || a->bg != b->bg || a->attr != b->attr);
}

glui32 glk_style_measure(winid_t win, glui32 styl, glui32 hint,
    glui32 *result)
{
    styleres_t *r;
    glui32 dummy;
    if (!result)
        result = &dummy;
    if (!win || styl >= style_NUMSTYLES)
        return FALSE;
    if (win->type != wintype_TextBuffer && win->type != wintype_TextGrid)
        return FALSE;
    r = &win->styles[styl];
    switch (hint) {
        case stylehint_Indentation:
        case stylehint_ParaIndentation:
        case stylehint_Size:
        case stylehint_Proportional:
            *result = 0;
            return TRUE;
        case stylehint_Justification:
            *result = stylehint_just_LeftFlush;
            return TRUE;
        case stylehint_Weight:
            *result = (r->attr & ATTR_BOLD) ? 1 : 0;
            return TRUE;
        case stylehint_Oblique:
            *result = (r->attr & ATTR_ITALIC) ? 1 : 0;
            return TRUE;
        case stylehint_TextColor:
            if (r->fg == COL_DEFAULT)
                return FALSE;
            *result = r->fg;
            return TRUE;
        case stylehint_BackColor:
            if (r->bg == COL_DEFAULT)
                return FALSE;
            *result = r->bg;
            return TRUE;
        case stylehint_ReverseColor:
            *result = (r->attr & ATTR_REVERSE) ? 1 : 0;
            return TRUE;
    }
    return FALSE;
}

/* ---- Window list ---- */

static int valid_win(window_t *win)
{
    return (win && win->magicnum == MAGIC_WINDOW_NUM);
}

static void buffer_init_lines(window_t *win)
{
    int i;
    for (i = 0; i < win->numlines; i++)
        free(win->lines[i].chars);
    free(win->lines);
    win->linesalloc = 64;
    win->lines = calloc(win->linesalloc, sizeof(bline_t));
    win->numlines = 1;
    win->unseen = 0;
    win->scroll = 0;
    win->more = FALSE;
}

static window_t *new_window(glui32 type, glui32 rock)
{
    window_t *win = calloc(1, sizeof(window_t));
    if (!win)
        return NULL;
    win->magicnum = MAGIC_WINDOW_NUM;
    win->rock = rock;
    win->type = type;
    win->zfg = ZC_DEFAULT;
    win->zbg = ZC_DEFAULT;
    win->echo_line = TRUE;
    win->str = gli_new_stream(strtype_Window, FALSE, TRUE, 0);
    win->str->win = win;
    resolve_styles(win);
    if (type == wintype_TextBuffer)
        buffer_init_lines(win);

    win->next = winlist;
    if (winlist)
        winlist->prev = win;
    winlist = win;

    if (gli_register_obj)
        win->disprock = (*gli_register_obj)(win, gidisp_Class_Window);
    return win;
}

static void unregister_linebuf(window_t *win)
{
    if (win->linebuf && gli_unregister_arr) {
        (*gli_unregister_arr)(win->linebuf, win->linebuflen,
            win->line_request_uni ? "&+#!Iu" : "&+#!Cn", win->inarrayrock);
    }
    win->linebuf = NULL;
    win->linebuflen = 0;
}

static void delete_window(window_t *win)
{
    int i;
    if (win->line_request)
        unregister_linebuf(win);
    if (gli_unregister_obj)
        (*gli_unregister_obj)(win, gidisp_Class_Window, win->disprock);
    win->magicnum = 0;
    gli_delete_stream(win->str);
    win->str = NULL;
    win->echostr = NULL;
    for (i = 0; i < win->numlines; i++)
        free(win->lines[i].chars);
    free(win->lines);
    free(win->grid);
    free(win->edit);
    free(win->terminators);

    if (win->prev)
        win->prev->next = win->next;
    else
        winlist = win->next;
    if (win->next)
        win->next->prev = win->prev;
    free(win);
}

static void delete_tree(window_t *win)
{
    if (win->type == wintype_Pair) {
        delete_tree(win->child1);
        delete_tree(win->child2);
    }
    delete_window(win);
}

static int is_descendant(window_t *anc, window_t *win)
{
    for (; win; win = win->parent) {
        if (win == anc)
            return TRUE;
    }
    return FALSE;
}

void gli_windows_unechostream(stream_t *str)
{
    window_t *win;
    for (win = winlist; win; win = win->next) {
        if (win->echostr == str)
            win->echostr = NULL;
    }
}

int gli_window_has_output(void)
{
    window_t *win;
    for (win = winlist; win; win = win->next) {
        if (win->type == wintype_TextBuffer
            && (win->numlines > 1 || win->lines[0].len))
            return TRUE;
    }
    return FALSE;
}

/* ---- Layout ---- */

static void grid_resize(window_t *win, int w, int h)
{
    tchar_t *ng;
    int x, y;
    if (w < 0) w = 0;
    if (h < 0) h = 0;
    if (w == win->gw && h == win->gh && (win->grid || !w || !h))
        return;
    ng = malloc(sizeof(tchar_t) * (w * h > 0 ? w * h : 1));
    for (y = 0; y < h; y++) {
        for (x = 0; x < w; x++) {
            tchar_t *t = &ng[y * w + x];
            if (x < win->gw && y < win->gh) {
                *t = win->grid[y * win->gw + x];
            }
            else {
                t->ch = ' ';
                t->style = style_Normal;
                t->zfg = ZC_DEFAULT;
                t->zbg = ZC_DEFAULT;
                t->rev = 0;
            }
        }
    }
    free(win->grid);
    win->grid = ng;
    win->gw = w;
    win->gh = h;
}

static void rearrange(window_t *win, grect_t box)
{
    win->bbox = box;
    if (win->type == wintype_TextGrid) {
        grid_resize(win, box.right - box.left, box.bottom - box.top);
    }
    else if (win->type == wintype_Pair) {
        int min, max, diff, split;
        grect_t box1 = box, box2 = box;
        window_t *ch1, *ch2;

        if (win->vertical) {
            min = box.left;
            max = box.right;
        }
        else {
            min = box.top;
            max = box.bottom;
        }
        diff = max - min;

        if (win->division == winmethod_Proportional) {
            split = (diff * (int)win->size) / 100;
        }
        else if (win->division == winmethod_Fixed) {
            window_t *key = win->key;
            if (key && (key->type == wintype_TextBuffer
                || key->type == wintype_TextGrid))
                split = (int)win->size;
            else
                split = 0;
        }
        else {
            split = diff / 2;
        }
        if (split > diff)
            split = diff;
        if (split < 0)
            split = 0;

        if (!win->backward)
            split = max - split;
        else
            split = min + split;

        if (win->vertical) {
            box1.right = split;
            box2.left = split;
        }
        else {
            box1.bottom = split;
            box2.top = split;
        }
        if (!win->backward) {
            ch1 = win->child1;
            ch2 = win->child2;
        }
        else {
            ch1 = win->child2;
            ch2 = win->child1;
        }
        rearrange(ch1, box1);
        rearrange(ch2, box2);
    }
}

void gli_windows_rearrange(void)
{
    grect_t box;
    box.left = 0;
    box.top = 0;
    box.right = gli_scr_w;
    box.bottom = gli_scr_h;
    if (gli_rootwin)
        rearrange(gli_rootwin, box);
}

/* ---- Glk window calls ---- */

winid_t glk_window_open(winid_t split, glui32 method, glui32 size,
    glui32 wintype, glui32 rock)
{
    window_t *newwin, *pairwin, *oldparent;
    glui32 dir, division;

    if (!gli_rootwin) {
        if (split) {
            gli_strict_warning("window_open: split must be NULL with no windows");
            return NULL;
        }
    }
    else {
        if (!valid_win(split)) {
            gli_strict_warning("window_open: invalid split window");
            return NULL;
        }
        dir = method & winmethod_DirMask;
        division = method & winmethod_DivisionMask;
        if (dir > winmethod_Below
            || (division != winmethod_Fixed
                && division != winmethod_Proportional)) {
            gli_strict_warning("window_open: invalid method");
            return NULL;
        }
    }

    if (wintype != wintype_TextBuffer && wintype != wintype_TextGrid
        && wintype != wintype_Blank)
        return NULL;   /* no graphics windows */

    newwin = new_window(wintype, rock);
    if (!newwin)
        return NULL;

    if (!split) {
        gli_rootwin = newwin;
    }
    else {
        dir = method & winmethod_DirMask;
        division = method & winmethod_DivisionMask;
        if (division == winmethod_Proportional && size > 100)
            size = 100;
        pairwin = new_window(wintype_Pair, 0);
        pairwin->dir = dir;
        pairwin->division = division;
        pairwin->size = size;
        pairwin->key = newwin;
        pairwin->vertical = (dir == winmethod_Left || dir == winmethod_Right);
        pairwin->backward = (dir == winmethod_Left || dir == winmethod_Above);

        oldparent = split->parent;
        pairwin->child1 = split;
        pairwin->child2 = newwin;
        split->parent = pairwin;
        newwin->parent = pairwin;
        pairwin->parent = oldparent;
        if (oldparent) {
            if (oldparent->child1 == split)
                oldparent->child1 = pairwin;
            else
                oldparent->child2 = pairwin;
        }
        else {
            gli_rootwin = pairwin;
        }
    }

    gli_windows_rearrange();
    return newwin;
}

void glk_window_close(winid_t win, stream_result_t *result)
{
    window_t *w;

    if (!valid_win(win)) {
        gli_strict_warning("window_close: invalid id");
        return;
    }
    gli_stream_fill_result(win->str, result);

    /* Forget this window as a key anywhere. */
    for (w = winlist; w; w = w->next) {
        if (w->type == wintype_Pair && w->key && is_descendant(win, w->key))
            w->key = NULL;
    }

    if (win == gli_rootwin) {
        gli_rootwin = NULL;
        delete_tree(win);
    }
    else {
        window_t *pairwin = win->parent;
        window_t *sibling = (pairwin->child1 == win)
            ? pairwin->child2 : pairwin->child1;
        window_t *grand = pairwin->parent;
        sibling->parent = grand;
        if (grand) {
            if (grand->child1 == pairwin)
                grand->child1 = sibling;
            else
                grand->child2 = sibling;
        }
        else {
            gli_rootwin = sibling;
        }
        delete_tree(win);
        delete_window(pairwin);
    }
    gli_windows_rearrange();
}

winid_t glk_window_get_root(void)
{
    return gli_rootwin;
}

winid_t glk_window_iterate(winid_t win, glui32 *rockptr)
{
    window_t *res;
    if (!win)
        res = winlist;
    else if (valid_win(win))
        res = win->next;
    else {
        gli_strict_warning("window_iterate: invalid id");
        res = NULL;
    }
    if (rockptr)
        *rockptr = res ? res->rock : 0;
    return res;
}

glui32 glk_window_get_rock(winid_t win)
{
    if (!valid_win(win)) {
        gli_strict_warning("window_get_rock: invalid id");
        return 0;
    }
    return win->rock;
}

glui32 glk_window_get_type(winid_t win)
{
    if (!valid_win(win)) {
        gli_strict_warning("window_get_type: invalid id");
        return 0;
    }
    return win->type;
}

winid_t glk_window_get_parent(winid_t win)
{
    if (!valid_win(win)) {
        gli_strict_warning("window_get_parent: invalid id");
        return NULL;
    }
    return win->parent;
}

winid_t glk_window_get_sibling(winid_t win)
{
    if (!valid_win(win)) {
        gli_strict_warning("window_get_sibling: invalid id");
        return NULL;
    }
    if (!win->parent)
        return NULL;
    return (win->parent->child1 == win)
        ? win->parent->child2 : win->parent->child1;
}

strid_t glk_window_get_stream(winid_t win)
{
    if (!valid_win(win)) {
        gli_strict_warning("window_get_stream: invalid id");
        return NULL;
    }
    return win->str;
}

void glk_window_set_echo_stream(winid_t win, strid_t str)
{
    if (!valid_win(win)) {
        gli_strict_warning("window_set_echo_stream: invalid id");
        return;
    }
    win->echostr = str;
}

strid_t glk_window_get_echo_stream(winid_t win)
{
    if (!valid_win(win)) {
        gli_strict_warning("window_get_echo_stream: invalid id");
        return NULL;
    }
    return win->echostr;
}

void glk_set_window(winid_t win)
{
    if (!win) {
        gli_stream_set_current(NULL);
        return;
    }
    if (!valid_win(win)) {
        gli_strict_warning("set_window: invalid id");
        return;
    }
    gli_stream_set_current(win->str);
}

void glk_window_get_size(winid_t win, glui32 *widthptr, glui32 *heightptr)
{
    glui32 w = 0, h = 0;
    if (!valid_win(win)) {
        gli_strict_warning("window_get_size: invalid id");
    }
    else if (win->type == wintype_TextBuffer
        || win->type == wintype_TextGrid) {
        w = win->bbox.right - win->bbox.left;
        h = win->bbox.bottom - win->bbox.top;
    }
    if (widthptr)
        *widthptr = w;
    if (heightptr)
        *heightptr = h;
}

void glk_window_get_arrangement(winid_t win, glui32 *methodptr,
    glui32 *sizeptr, winid_t *keywinptr)
{
    if (!valid_win(win) || win->type != wintype_Pair) {
        gli_strict_warning("window_get_arrangement: not a pair window");
        return;
    }
    if (methodptr)
        *methodptr = win->dir | win->division;
    if (sizeptr)
        *sizeptr = win->size;
    if (keywinptr)
        *keywinptr = win->key;
}

void glk_window_set_arrangement(winid_t win, glui32 method, glui32 size,
    winid_t keywin)
{
    glui32 newdir;
    int newvertical, newbackward;

    if (!valid_win(win) || win->type != wintype_Pair) {
        gli_strict_warning("window_set_arrangement: not a pair window");
        return;
    }
    if (keywin) {
        if (!valid_win(keywin) || keywin->type == wintype_Pair
            || !is_descendant(win, keywin)) {
            gli_strict_warning("window_set_arrangement: bad keywin");
            return;
        }
    }
    else {
        keywin = win->key;
    }
    newdir = method & winmethod_DirMask;
    newvertical = (newdir == winmethod_Left || newdir == winmethod_Right);
    newbackward = (newdir == winmethod_Left || newdir == winmethod_Above);
    if (newvertical != win->vertical) {
        gli_strict_warning("window_set_arrangement: cannot change axis");
        return;
    }
    if (newbackward != win->backward) {
        window_t *tmp = win->child1;
        win->child1 = win->child2;
        win->child2 = tmp;
    }
    win->dir = newdir;
    win->division = method & winmethod_DivisionMask;
    win->size = size;
    win->key = keywin;
    win->backward = newbackward;
    gli_windows_rearrange();
}

void glk_window_move_cursor(winid_t win, glui32 xpos, glui32 ypos)
{
    if (!valid_win(win)) {
        gli_strict_warning("window_move_cursor: invalid id");
        return;
    }
    if (win->type != wintype_TextGrid) {
        gli_strict_warning("window_move_cursor: not a grid window");
        return;
    }
    if (xpos > 0x7FFF) xpos = 0x7FFF;
    if (ypos > 0x7FFF) ypos = 0x7FFF;
    win->curx = xpos;
    win->cury = ypos;
}

void glk_window_clear(winid_t win)
{
    int i;
    if (!valid_win(win)) {
        gli_strict_warning("window_clear: invalid id");
        return;
    }
    if (win->line_request) {
        gli_strict_warning("window_clear: window has pending line request");
        return;
    }
    if (win->type == wintype_TextBuffer) {
        buffer_init_lines(win);
    }
    else if (win->type == wintype_TextGrid) {
        for (i = 0; i < win->gw * win->gh; i++) {
            win->grid[i].ch = ' ';
            win->grid[i].style = style_Normal;
            win->grid[i].zfg = win->zfg;
            win->grid[i].zbg = win->zbg;
            win->grid[i].rev = win->rev;
        }
        win->curx = 0;
        win->cury = 0;
    }
}

/* ---- Output ---- */

static void line_append(bline_t *ln, tchar_t *tc)
{
    if (ln->len >= ln->cap) {
        ln->cap = ln->cap ? ln->cap * 2 : 64;
        ln->chars = realloc(ln->chars, ln->cap * sizeof(tchar_t));
    }
    ln->chars[ln->len++] = *tc;
    ln->cache_w = -1;
}

static void buffer_newline(window_t *win)
{
    if (win->numlines >= MAXLINES) {
        int i;
        for (i = 0; i < TRIMLINES; i++)
            free(win->lines[i].chars);
        memmove(win->lines, win->lines + TRIMLINES,
            (win->numlines - TRIMLINES) * sizeof(bline_t));
        win->numlines -= TRIMLINES;
        win->unseen -= TRIMLINES;
        if (win->unseen < 0)
            win->unseen = 0;
    }
    if (win->numlines >= win->linesalloc) {
        win->linesalloc *= 2;
        win->lines = realloc(win->lines, win->linesalloc * sizeof(bline_t));
    }
    memset(&win->lines[win->numlines], 0, sizeof(bline_t));
    win->numlines++;
}

static void put_tchar(window_t *win, glui32 ch, int style)
{
    tchar_t tc;
    tc.ch = ch;
    tc.style = style;
    tc.zfg = win->zfg;
    tc.zbg = win->zbg;
    tc.rev = win->rev;

    if (win->type == wintype_TextBuffer) {
        if (ch == '\n')
            buffer_newline(win);
        else
            line_append(&win->lines[win->numlines - 1], &tc);
    }
    else if (win->type == wintype_TextGrid) {
        if (ch == '\n') {
            win->curx = 0;
            win->cury++;
            return;
        }
        if (win->curx >= win->gw) {
            win->curx = 0;
            win->cury++;
        }
        if (win->cury >= win->gh || win->gw <= 0)
            return;
        win->grid[win->cury * win->gw + win->curx] = tc;
        win->curx++;
    }
}

void gli_window_put_char(window_t *win, glui32 ch)
{
    put_tchar(win, ch, win->style);
}

void gli_window_set_style(window_t *win, glui32 val)
{
    if (val >= style_NUMSTYLES)
        val = style_Normal;
    win->style = val;
}

/* ---- Gargoyle colour extension ---- */

static void set_zcolors(stream_t *str, glui32 fg, glui32 bg)
{
    window_t *win;
    if (!str || str->type != strtype_Window)
        return;
    win = str->win;
    if (fg == ZC_DEFAULT)
        win->zfg = ZC_DEFAULT;
    else if (fg < 0x1000000)
        win->zfg = fg;
    if (bg == ZC_DEFAULT)
        win->zbg = ZC_DEFAULT;
    else if (bg < 0x1000000)
        win->zbg = bg;
}

void garglk_set_zcolors(glui32 fg, glui32 bg)
{
    set_zcolors(glk_stream_get_current(), fg, bg);
}

void garglk_set_zcolors_stream(strid_t str, glui32 fg, glui32 bg)
{
    set_zcolors(str, fg, bg);
}

void garglk_set_reversevideo(glui32 reverse)
{
    stream_t *str = glk_stream_get_current();
    if (str && str->type == strtype_Window)
        str->win->rev = (reverse != 0);
}

void garglk_set_reversevideo_stream(strid_t str, glui32 reverse)
{
    if (str && str->type == strtype_Window)
        str->win->rev = (reverse != 0);
}

/* ---- Rendering ---- */

static void tchar_colours(window_t *win, tchar_t *tc, glui32 *fg,
    glui32 *bg, int *attr)
{
    styleres_t *s = &win->styles[tc->style < style_NUMSTYLES
        ? tc->style : 0];
    *fg = s->fg;
    *bg = s->bg;
    *attr = s->attr;
    if (tc->zfg != ZC_DEFAULT)
        *fg = tc->zfg;
    if (tc->zbg != ZC_DEFAULT)
        *bg = tc->zbg;
    if (tc->rev)
        *attr ^= ATTR_REVERSE;
}

typedef struct row_struct {
    int line;   /* index into lines, or -1 for the virtual input line */
    int start, end;
} row_t;

/* Word-wrap chars[0..len) at width w. Calls back with each row; returns
   the row count. */
static int wrap_line(tchar_t *chars, int len, int w,
    void (*emit)(void *rock, int start, int end), void *rock)
{
    int start = 0, rows = 0, i, brk;
    if (w <= 0)
        w = 1;
    if (len == 0) {
        if (emit)
            emit(rock, 0, 0);
        return 1;
    }
    while (start < len) {
        if (len - start <= w) {
            if (emit)
                emit(rock, start, len);
            rows++;
            break;
        }
        brk = -1;
        for (i = start + w; i > start; i--) {
            if (chars[i].ch == ' ') {
                brk = i;
                break;
            }
        }
        if (brk < 0) {
            if (emit)
                emit(rock, start, start + w);
            start += w;
        }
        else {
            if (emit)
                emit(rock, start, brk);
            start = brk + 1;
        }
        rows++;
    }
    return rows;
}

static int line_rows(bline_t *ln, int w)
{
    if (ln->cache_w != w) {
        ln->cache_rows = wrap_line(ln->chars, ln->len, w, NULL, NULL);
        ln->cache_w = w;
    }
    return ln->cache_rows;
}

/* The last line plus any line input in progress, as one array. */
static tchar_t *tail_line(window_t *win, int *lenptr)
{
    bline_t *ln = &win->lines[win->numlines - 1];
    tchar_t *arr;
    int i, n = ln->len + (win->line_request ? win->editlen : 0);
    arr = malloc(sizeof(tchar_t) * (n ? n : 1));
    memcpy(arr, ln->chars, ln->len * sizeof(tchar_t));
    if (win->line_request) {
        for (i = 0; i < win->editlen; i++) {
            tchar_t *t = &arr[ln->len + i];
            t->ch = win->edit[i];
            t->style = style_Input;
            t->zfg = ZC_DEFAULT;
            t->zbg = ZC_DEFAULT;
            t->rev = 0;
        }
    }
    *lenptr = n;
    return arr;
}

static int buffer_total_rows(window_t *win, int w, int from)
{
    int i, total = 0, tlen;
    tchar_t *tail;
    for (i = from; i < win->numlines - 1; i++)
        total += line_rows(&win->lines[i], w);
    tail = tail_line(win, &tlen);
    total += wrap_line(tail, tlen, w, NULL, NULL);
    free(tail);
    return total;
}

int gli_buffer_rows_unseen(window_t *win)
{
    int w = win->bbox.right - win->bbox.left;
    return buffer_total_rows(win, w, win->unseen);
}

void gli_buffer_mark_seen(window_t *win)
{
    win->unseen = win->numlines - 1;
    win->more = FALSE;
    win->scroll = 0;
}

void gli_buffer_scroll(window_t *win, int delta)
{
    int w = win->bbox.right - win->bbox.left;
    int h = win->bbox.bottom - win->bbox.top;
    int maxscroll = buffer_total_rows(win, w, 0) - h;
    win->scroll += delta;
    if (win->scroll > maxscroll)
        win->scroll = maxscroll;
    if (win->scroll < 0)
        win->scroll = 0;
}

/* Called at the start of each glk_select: if more output arrived than
   fits, show it from the top and wait for keypresses to page on. */
void gli_buffer_check_more(window_t *win);
void gli_buffer_check_more(window_t *win)
{
    int w = win->bbox.right - win->bbox.left;
    int h = win->bbox.bottom - win->bbox.top;
    int unseen, total;
    if (win->more || h <= 1)
        return;
    unseen = buffer_total_rows(win, w, win->unseen);
    if (unseen <= h) {
        gli_buffer_mark_seen(win);
        return;
    }
    total = buffer_total_rows(win, w, 0);
    win->more = TRUE;
    /* First unseen row at the top; leave the bottom row for MORE. */
    win->scroll = unseen - (h - 1);
    if (win->scroll > total - h)
        win->scroll = total - h;
}

/* Page on; returns TRUE when the window has caught up. */
int gli_buffer_page(window_t *win);
int gli_buffer_page(window_t *win)
{
    int h = win->bbox.bottom - win->bbox.top;
    win->scroll -= (h - 2 > 1) ? h - 2 : 1;
    if (win->scroll <= 0) {
        gli_buffer_mark_seen(win);
        return TRUE;
    }
    return FALSE;
}

struct rowcollect {
    row_t *rows;
    int n, cap;
    int line;
};

static void collect_row(void *rock, int start, int end)
{
    struct rowcollect *rc = rock;
    if (rc->n >= rc->cap) {
        rc->cap = rc->cap ? rc->cap * 2 : 64;
        rc->rows = realloc(rc->rows, rc->cap * sizeof(row_t));
    }
    rc->rows[rc->n].line = rc->line;
    rc->rows[rc->n].start = start;
    rc->rows[rc->n].end = end;
    rc->n++;
}

static void draw_text_row(window_t *win, tchar_t *chars, int start, int end,
    int x0, int y)
{
    int i;
    for (i = start; i < end; i++) {
        glui32 fg, bg;
        int attr;
        tchar_colours(win, &chars[i], &fg, &bg, &attr);
        gli_scr_put(x0 + (i - start), y, chars[i].ch, fg, bg, attr);
    }
}

static void render_buffer(window_t *win, int *curx, int *cury)
{
    int w = win->bbox.right - win->bbox.left;
    int h = win->bbox.bottom - win->bbox.top;
    int want, li, first, y, tlen;
    struct rowcollect rc;
    tchar_t *tail;
    int rowstart;   /* index of first row in rc (in display order) */

    if (w <= 0 || h <= 0)
        return;

    memset(&rc, 0, sizeof(rc));
    want = h + win->scroll;
    tail = tail_line(win, &tlen);

    /* Collect rows bottom-up, a line at a time, until we have enough.
       Rows of each line are appended in order, so we keep per-line
       blocks and reverse the block order at the end. */
    {
        row_t *blocks = NULL;
        int nblocks = 0, total = 0, cap = 0, i;

        for (li = win->numlines - 1; li >= 0 && total < want; li--) {
            int before = rc.n;
            rc.line = li;
            if (li == win->numlines - 1)
                wrap_line(tail, tlen, w, collect_row, &rc);
            else
                wrap_line(win->lines[li].chars, win->lines[li].len, w,
                    collect_row, &rc);
            /* Remember the block boundary. */
            if (nblocks >= cap) {
                cap = cap ? cap * 2 : 64;
                blocks = realloc(blocks, cap * sizeof(row_t));
            }
            blocks[nblocks].start = before;
            blocks[nblocks].end = rc.n;
            nblocks++;
            total += rc.n - before;
        }

        /* Reorder into display order. */
        {
            row_t *ordered = malloc(sizeof(row_t) * (rc.n ? rc.n : 1));
            int k = 0, b;
            for (b = nblocks - 1; b >= 0; b--) {
                for (i = blocks[b].start; i < blocks[b].end; i++)
                    ordered[k++] = rc.rows[i];
            }
            free(rc.rows);
            rc.rows = ordered;
        }
        free(blocks);
    }

    if (win->scroll > rc.n - h)
        win->scroll = (rc.n - h > 0) ? rc.n - h : 0;

    if (rc.n <= h) {
        rowstart = 0;
    }
    else {
        rowstart = rc.n - h - win->scroll;
        if (rowstart < 0)
            rowstart = 0;
    }

    for (y = 0; y < h && rowstart + y < rc.n; y++) {
        row_t *r = &rc.rows[rowstart + y];
        tchar_t *chars = (r->line == win->numlines - 1)
            ? tail : win->lines[r->line].chars;
        draw_text_row(win, chars, r->start, r->end, win->bbox.left,
            win->bbox.top + y);
    }

    /* Cursor for line input: find the row holding the caret. */
    if (win->line_request && curx && win->scroll == 0) {
        int ci = win->lines[win->numlines - 1].len + win->editpos;
        for (first = rc.n - 1; first >= rowstart; first--) {
            row_t *r = &rc.rows[first];
            if (r->line != win->numlines - 1)
                break;
            if (ci >= r->start) {
                int x = ci - r->start;
                if (x > w - 1)
                    x = w - 1;
                *curx = win->bbox.left + x;
                *cury = win->bbox.top + (first - rowstart);
                break;
            }
        }
    }

    if (win->more) {
        const char *msg = " -- MORE -- ";
        int i;
        for (i = 0; msg[i] && i < w; i++)
            gli_scr_put(win->bbox.left + i, win->bbox.bottom - 1, msg[i],
                COL_DEFAULT, COL_DEFAULT, ATTR_REVERSE | ATTR_BOLD);
    }
    else if (win->scroll > 0) {
        const char *msg = " -- scrollback: PgDn to return -- ";
        int i;
        for (i = 0; msg[i] && i < w; i++)
            gli_scr_put(win->bbox.left + i, win->bbox.bottom - 1, msg[i],
                COL_DEFAULT, COL_DEFAULT, ATTR_REVERSE);
    }

    free(rc.rows);
    free(tail);
}

static void render_grid(window_t *win, int *curx, int *cury)
{
    int x, y;
    for (y = 0; y < win->gh; y++) {
        for (x = 0; x < win->gw; x++) {
            tchar_t *tc = &win->grid[y * win->gw + x];
            glui32 fg, bg;
            int attr;
            tchar_colours(win, tc, &fg, &bg, &attr);
            gli_scr_put(win->bbox.left + x, win->bbox.top + y, tc->ch,
                fg, bg, attr);
        }
    }
    if (win->line_request && win->cury < win->gh) {
        int i;
        for (i = 0; i < win->editlen && win->curx + i < win->gw; i++) {
            tchar_t tc;
            glui32 fg, bg;
            int attr;
            tc.ch = win->edit[i];
            tc.style = style_Input;
            tc.zfg = ZC_DEFAULT;
            tc.zbg = ZC_DEFAULT;
            tc.rev = 0;
            tchar_colours(win, &tc, &fg, &bg, &attr);
            gli_scr_put(win->bbox.left + win->curx + i,
                win->bbox.top + win->cury, tc.ch, fg, bg, attr);
        }
        if (curx) {
            *curx = win->bbox.left + win->curx + win->editpos;
            *cury = win->bbox.top + win->cury;
        }
    }
}

static void render_tree(window_t *win, window_t *focus, int *curx,
    int *cury)
{
    int *cx = (win == focus) ? curx : NULL;
    int *cy = (win == focus) ? cury : NULL;
    switch (win->type) {
        case wintype_Pair:
            render_tree(win->child1, focus, curx, cury);
            render_tree(win->child2, focus, curx, cury);
            break;
        case wintype_TextBuffer:
            render_buffer(win, cx, cy);
            break;
        case wintype_TextGrid:
            render_grid(win, cx, cy);
            break;
    }
}

void gli_windows_render(int *curx, int *cury, int *showcursor)
{
    window_t *focus = gli_focus_window();
    *curx = -1;
    *cury = -1;
    gli_scr_begin();
    if (gli_rootwin)
        render_tree(gli_rootwin, focus, curx, cury);
    *showcursor = (focus && focus->line_request && *curx >= 0);
}

void gli_draw_overlay(const char *text, glui32 *edit, int editlen,
    int editpos, int *curx)
{
    int x = 0, y = gli_scr_h - 1, i;
    for (i = 0; i < gli_scr_w; i++)
        gli_scr_put(i, y, ' ', COL_DEFAULT, COL_DEFAULT, ATTR_REVERSE);
    for (i = 0; text[i] && x < gli_scr_w; i++, x++)
        gli_scr_put(x, y, (unsigned char)text[i], COL_DEFAULT, COL_DEFAULT,
            ATTR_REVERSE | ATTR_BOLD);
    if (curx)
        *curx = x + editpos;
    for (i = 0; edit && i < editlen && x < gli_scr_w; i++, x++)
        gli_scr_put(x, y, edit[i], COL_DEFAULT, COL_DEFAULT, ATTR_REVERSE);
}

/* ---- Input requests ---- */

window_t *gli_focus_window(void)
{
    window_t *win, *best = NULL;
    for (win = winlist; win; win = win->next) {
        if ((win->line_request || win->char_request)
            && (!best || win->reqseq > best->reqseq))
            best = win;
    }
    return best;
}

static int check_input_window(window_t *win, const char *fn)
{
    char msg[128];
    if (!valid_win(win)) {
        snprintf(msg, sizeof(msg), "%s: invalid id", fn);
        gli_strict_warning(msg);
        return FALSE;
    }
    if (win->type != wintype_TextBuffer && win->type != wintype_TextGrid) {
        snprintf(msg, sizeof(msg), "%s: window cannot accept input", fn);
        gli_strict_warning(msg);
        return FALSE;
    }
    if (win->char_request || win->line_request) {
        snprintf(msg, sizeof(msg), "%s: window already has keyboard request",
            fn);
        gli_strict_warning(msg);
        return FALSE;
    }
    return TRUE;
}

void glk_request_char_event(winid_t win)
{
    if (!check_input_window(win, "request_char_event"))
        return;
    win->char_request = TRUE;
    win->char_request_uni = FALSE;
    win->reqseq = ++gli_reqcounter;
}

void glk_request_char_event_uni(winid_t win)
{
    if (!check_input_window(win, "request_char_event_uni"))
        return;
    win->char_request = TRUE;
    win->char_request_uni = TRUE;
    win->reqseq = ++gli_reqcounter;
}

static void start_line(window_t *win, void *buf, glui32 maxlen,
    glui32 initlen, int uni)
{
    glui32 i;
    win->line_request = TRUE;
    win->line_request_uni = uni;
    win->linebuf = buf;
    win->linebuflen = maxlen;
    win->reqseq = ++gli_reqcounter;
    free(win->edit);
    win->edit = malloc(sizeof(glui32) * (maxlen + 1));
    if (initlen > maxlen)
        initlen = maxlen;
    for (i = 0; i < initlen; i++) {
        win->edit[i] = uni ? ((glui32 *)buf)[i]
            : ((unsigned char *)buf)[i];
    }
    win->editlen = initlen;
    win->editpos = initlen;
    if (gli_register_arr) {
        win->inarrayrock = (*gli_register_arr)(buf, maxlen,
            uni ? "&+#!Iu" : "&+#!Cn");
    }
}

void glk_request_line_event(winid_t win, char *buf, glui32 maxlen,
    glui32 initlen)
{
    if (!check_input_window(win, "request_line_event"))
        return;
    start_line(win, buf, maxlen, initlen, FALSE);
}

void glk_request_line_event_uni(winid_t win, glui32 *buf, glui32 maxlen,
    glui32 initlen)
{
    if (!check_input_window(win, "request_line_event_uni"))
        return;
    start_line(win, buf, maxlen, initlen, TRUE);
}

void glk_cancel_char_event(winid_t win)
{
    if (!valid_win(win)) {
        gli_strict_warning("cancel_char_event: invalid id");
        return;
    }
    win->char_request = FALSE;
}

void glk_cancel_line_event(winid_t win, event_t *ev)
{
    event_t dummy;
    if (!ev)
        ev = &dummy;
    ev->type = evtype_None;
    ev->win = NULL;
    ev->val1 = 0;
    ev->val2 = 0;
    if (!valid_win(win)) {
        gli_strict_warning("cancel_line_event: invalid id");
        return;
    }
    if (win->line_request)
        gli_window_finish_line(win, ev, 0);
}

void glk_request_mouse_event(winid_t win)
{
}

void glk_cancel_mouse_event(winid_t win)
{
}

void glk_set_echo_line_event(winid_t win, glui32 val)
{
    if (valid_win(win))
        win->echo_line = (val != 0);
}

void glk_set_terminators_line_event(winid_t win, glui32 *keycodes,
    glui32 count)
{
    if (!valid_win(win))
        return;
    free(win->terminators);
    win->terminators = NULL;
    win->numterminators = 0;
    if (keycodes && count) {
        win->terminators = malloc(sizeof(glui32) * count);
        memcpy(win->terminators, keycodes, sizeof(glui32) * count);
        win->numterminators = count;
    }
}

/* ---- Line editing ---- */

#define HISTLEN (50)
static glui32 *history[HISTLEN];
static int histlens[HISTLEN];
static int histcount = 0;
static int histpos = -1;    /* -1: not browsing */

static void hist_add(glui32 *buf, int len)
{
    int i;
    if (len == 0)
        return;
    if (histcount && histlens[0] == len
        && !memcmp(history[0], buf, len * sizeof(glui32)))
        return;
    if (histcount == HISTLEN) {
        free(history[HISTLEN - 1]);
        histcount--;
    }
    for (i = histcount; i > 0; i--) {
        history[i] = history[i - 1];
        histlens[i] = histlens[i - 1];
    }
    history[0] = malloc(sizeof(glui32) * len);
    memcpy(history[0], buf, sizeof(glui32) * len);
    histlens[0] = len;
    histcount++;
}

/* Edit a glui32 buffer in place. Used for window line input and for the
   library's own prompts. Returns TRUE if the key was an editing key. */
int gli_edit_buffer(glui32 *buf, int *len, int *pos, int maxlen, glui32 key);
int gli_edit_buffer(glui32 *buf, int *len, int *pos, int maxlen, glui32 key)
{
    switch (key) {
        case keycode_Left:
            if (*pos > 0) (*pos)--;
            return TRUE;
        case keycode_Right:
            if (*pos < *len) (*pos)++;
            return TRUE;
        case keycode_Home:
            *pos = 0;
            return TRUE;
        case keycode_End:
            *pos = *len;
            return TRUE;
        case keycode_Delete:
            if (*pos > 0) {
                memmove(buf + *pos - 1, buf + *pos,
                    (*len - *pos) * sizeof(glui32));
                (*pos)--;
                (*len)--;
            }
            return TRUE;
        case KEY_FDEL:
            if (*pos < *len) {
                memmove(buf + *pos, buf + *pos + 1,
                    (*len - *pos - 1) * sizeof(glui32));
                (*len)--;
            }
            return TRUE;
        case KEY_KILLLINE:
            *len = 0;
            *pos = 0;
            return TRUE;
        case KEY_KILLEOL:
            *len = *pos;
            return TRUE;
    }
    if (key >= 0x20 && key < 0x110000 && !(key >= 0x7F && key < 0xA0)) {
        if (*len < maxlen) {
            memmove(buf + *pos + 1, buf + *pos,
                (*len - *pos) * sizeof(glui32));
            buf[*pos] = key;
            (*pos)++;
            (*len)++;
        }
        return TRUE;
    }
    return FALSE;
}

/* Returns 0 to keep editing, keycode_Return or a terminator key when the
   line is done. */
int gli_window_edit_key(window_t *win, glui32 key)
{
    int i, maxlen = win->linebuflen;

    if (key == keycode_Return)
        return (int)keycode_Return;
    for (i = 0; i < win->numterminators; i++) {
        if (win->terminators[i] == key)
            return (int)key;
    }

    if (key == keycode_PageUp || key == keycode_PageDown) {
        window_t *bw = (win->type == wintype_TextBuffer) ? win : NULL;
        if (!bw) {
            window_t *w;
            for (w = gli_rootwin ? winlist : NULL; w; w = w->next)
                if (w->type == wintype_TextBuffer) { bw = w; break; }
        }
        if (bw) {
            int h = bw->bbox.bottom - bw->bbox.top;
            gli_buffer_scroll(bw, (key == keycode_PageUp ? 1 : -1)
                * (h > 2 ? h - 2 : 1));
        }
        return 0;
    }

    if (key == keycode_Up || key == keycode_Down) {
        if (key == keycode_Up && histpos + 1 < histcount)
            histpos++;
        else if (key == keycode_Down && histpos >= 0)
            histpos--;
        else
            return 0;
        if (histpos < 0) {
            win->editlen = 0;
        }
        else {
            int n = histlens[histpos];
            if (n > maxlen)
                n = maxlen;
            memcpy(win->edit, history[histpos], n * sizeof(glui32));
            win->editlen = n;
        }
        win->editpos = win->editlen;
        return 0;
    }

    if (win->type == wintype_TextGrid) {
        int room = win->gw - win->curx;
        if (room < maxlen)
            maxlen = (room > 0) ? room : 0;
    }
    if (!win->line_request_uni && key >= 0x100 && key < 0x110000)
        key = '?';
    if (gli_edit_buffer(win->edit, &win->editlen, &win->editpos, maxlen,
        key)) {
        if (win->type == wintype_TextBuffer)
            win->scroll = 0;
    }
    return 0;
}

void gli_window_finish_line(window_t *win, event_t *ev, glui32 termkey)
{
    int i, len = win->editlen;
    if (len > (int)win->linebuflen)
        len = win->linebuflen;

    if (!win->line_request_uni) {
        unsigned char *b = win->linebuf;
        for (i = 0; i < len; i++)
            b[i] = (win->edit[i] < 0x100) ? win->edit[i] : '?';
    }
    else {
        glui32 *b = win->linebuf;
        for (i = 0; i < len; i++)
            b[i] = win->edit[i];
    }

    win->line_request = FALSE;
    if (termkey == keycode_Return || termkey == 0)
        hist_add(win->edit, len);
    histpos = -1;

    if (win->echo_line) {
        if (win->type == wintype_TextBuffer) {
            for (i = 0; i < len; i++)
                put_tchar(win, win->edit[i], style_Input);
            put_tchar(win, '\n', style_Input);
        }
        else if (win->type == wintype_TextGrid) {
            for (i = 0; i < len; i++)
                put_tchar(win, win->edit[i], style_Input);
            win->curx = 0;
            win->cury++;
        }
    }
    if (win->echostr) {
        if (!win->line_request_uni)
            gli_stream_echo_line(win->echostr, win->linebuf, len);
        else
            gli_stream_echo_line_uni(win->echostr, win->linebuf, len);
    }

    unregister_linebuf(win);
    win->line_request_uni = FALSE;
    win->editlen = 0;
    win->editpos = 0;

    ev->type = evtype_LineInput;
    ev->win = win;
    ev->val1 = len;
    ev->val2 = (termkey == keycode_Return) ? 0 : termkey;
}

/* ---- Unsupported features: images and hyperlinks ---- */

#ifdef GLK_MODULE_IMAGE

glui32 glk_image_draw(winid_t win, glui32 image, glsi32 val1, glsi32 val2)
{
    return FALSE;
}

glui32 glk_image_draw_scaled(winid_t win, glui32 image,
    glsi32 val1, glsi32 val2, glui32 width, glui32 height)
{
    return FALSE;
}

glui32 glk_image_get_info(glui32 image, glui32 *width, glui32 *height)
{
    return FALSE;
}

void glk_window_flow_break(winid_t win)
{
}

void glk_window_erase_rect(winid_t win,
    glsi32 left, glsi32 top, glui32 width, glui32 height)
{
}

void glk_window_fill_rect(winid_t win, glui32 color,
    glsi32 left, glsi32 top, glui32 width, glui32 height)
{
}

void glk_window_set_background_color(winid_t win, glui32 color)
{
}

#endif /* GLK_MODULE_IMAGE */

#ifdef GLK_MODULE_HYPERLINKS

void glk_set_hyperlink(glui32 linkval)
{
}

void glk_set_hyperlink_stream(strid_t str, glui32 linkval)
{
}

void glk_request_hyperlink_event(winid_t win)
{
}

void glk_cancel_hyperlink_event(winid_t win)
{
}

#endif /* GLK_MODULE_HYPERLINKS */
