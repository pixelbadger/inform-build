/* agevent.c: events, timers, prompts and miscellany for AnsiGlk. */

#define _DEFAULT_SOURCE
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include "glk.h"
#include "ansiglk.h"

extern void gli_buffer_check_more(window_t *win);
extern int gli_buffer_page(window_t *win);
extern int gli_edit_buffer(glui32 *buf, int *len, int *pos, int maxlen,
    glui32 key);

int gli_utf8output = TRUE;
int gli_utf8input = TRUE;

gidispatch_rock_t (*gli_register_obj)(void *obj, glui32 objclass) = NULL;
void (*gli_unregister_obj)(void *obj, glui32 objclass,
    gidispatch_rock_t objrock) = NULL;
gidispatch_rock_t (*gli_register_arr)(void *array, glui32 len,
    char *typecode) = NULL;
void (*gli_unregister_arr)(void *array, glui32 len, char *typecode,
    gidispatch_rock_t objrock) = NULL;

static unsigned char char_tolower_table[256];
static unsigned char char_toupper_table[256];

static glui32 timer_interval = 0;   /* ms; 0 = off */
static double timer_next = 0;       /* monotonic ms of the next tick */

static void (*interrupt_handler)(void) = NULL;

void gli_initialize_misc(void);
void gli_initialize_misc(void)
{
    int ix, res;
    for (ix = 0; ix < 256; ix++) {
        char_toupper_table[ix] = ix;
        char_tolower_table[ix] = ix;
    }
    for (ix = 0; ix < 256; ix++) {
        if (ix >= 'A' && ix <= 'Z')
            res = ix + ('a' - 'A');
        else if (ix >= 0xC0 && ix <= 0xDE && ix != 0xD7)
            res = ix + 0x20;
        else
            res = 0;
        if (res) {
            char_tolower_table[ix] = res;
            char_toupper_table[res] = ix;
        }
    }
}

void gli_warning(const char *msg)
{
    static FILE *logf = NULL;
    static int tried = FALSE;
    if (!tried) {
        char *path = getenv("ANSIGLK_LOG");
        tried = TRUE;
        if (path && *path)
            logf = fopen(path, "a");
    }
    if (logf) {
        fprintf(logf, "Glk library error: %s\n", msg);
        fflush(logf);
    }
}

static double now_ms(void)
{
    struct timespec ts;
    clock_gettime(CLOCK_MONOTONIC, &ts);
    return ts.tv_sec * 1000.0 + ts.tv_nsec / 1000000.0;
}

unsigned char glk_char_to_lower(unsigned char ch)
{
    return char_tolower_table[ch];
}

unsigned char glk_char_to_upper(unsigned char ch)
{
    return char_toupper_table[ch];
}

void glk_set_interrupt_handler(void (*func)(void))
{
    interrupt_handler = func;
}

void glk_tick(void)
{
}

void glk_request_timer_events(glui32 millisecs)
{
    timer_interval = millisecs;
    if (millisecs)
        timer_next = now_ms() + millisecs;
}

/* ---- Screen refresh ---- */

static void refresh(void)
{
    int cx, cy, show;
    gli_windows_render(&cx, &cy, &show);
    gli_scr_flush(cx, cy, show);
}

static void handle_resize(void)
{
    window_t *win;
    gli_resized = FALSE;
    gli_scr_measure();
    gli_windows_rearrange();
    gli_scr_invalidate();
    for (win = glk_window_iterate(NULL, NULL); win;
        win = glk_window_iterate(win, NULL)) {
        if (win->type == wintype_TextBuffer && win->more) {
            win->more = FALSE;
            win->scroll = 0;
            gli_buffer_check_more(win);
        }
    }
}

static void quit_now(void)
{
    if (interrupt_handler)
        interrupt_handler();
    gli_term_restore();
    exit(0);
}

/* The buffer window currently paging through MORE, if any. */
static window_t *more_window(void)
{
    window_t *win;
    for (win = glk_window_iterate(NULL, NULL); win;
        win = glk_window_iterate(win, NULL)) {
        if (win->type == wintype_TextBuffer && win->more)
            return win;
    }
    return NULL;
}

static void mark_all_seen(void)
{
    window_t *win;
    for (win = glk_window_iterate(NULL, NULL); win;
        win = glk_window_iterate(win, NULL)) {
        if (win->type == wintype_TextBuffer)
            gli_buffer_mark_seen(win);
    }
}

static int timer_due(event_t *event)
{
    double t;
    if (!timer_interval)
        return FALSE;
    t = now_ms();
    if (t < timer_next)
        return FALSE;
    timer_next += timer_interval;
    if (timer_next < t)
        timer_next = t + timer_interval;
    event->type = evtype_Timer;
    return TRUE;
}

void glk_select(event_t *event)
{
    window_t *win;

    gli_event_clearevent(event);

    for (win = glk_window_iterate(NULL, NULL); win;
        win = glk_window_iterate(win, NULL)) {
        if (win->type == wintype_TextBuffer)
            gli_buffer_check_more(win);
    }

    while (1) {
        glui32 key;
        int timeout = -1;
        window_t *focus;

        if (gli_resized) {
            handle_resize();
            event->type = evtype_Arrange;
            return;
        }
        if (timer_due(event))
            return;

        refresh();

        if (timer_interval) {
            double wait = timer_next - now_ms();
            timeout = (wait <= 0) ? 0 : (int)wait + 1;
        }

        key = gli_read_key(timeout);
        if (key == KEY_TIMEOUT || key == KEY_SIGNAL)
            continue;
        if (key == KEY_EOF)
            quit_now();
        if (key == KEY_REDRAW) {
            gli_scr_invalidate();
            continue;
        }

        win = more_window();
        if (win) {
            if (key == keycode_PageUp) {
                int h = win->bbox.bottom - win->bbox.top;
                gli_buffer_scroll(win, h > 2 ? h - 2 : 1);
            }
            else {
                gli_buffer_page(win);
            }
            continue;
        }

        focus = gli_focus_window();
        if (!focus)
            continue;

        if (focus->char_request) {
            if (key == KEY_FDEL)
                key = keycode_Delete;
            else if (key >= KEY_NONE && key < 0xFFFFFF00U)
                continue;   /* internal editing keys */
            if (!focus->char_request_uni && key >= 0x100
                && key < 0xFFFFFF00U)
                key = '?';
            focus->char_request = FALSE;
            mark_all_seen();
            event->type = evtype_CharInput;
            event->win = focus;
            event->val1 = key;
            return;
        }

        if (focus->line_request) {
            glui32 done = (glui32)gli_window_edit_key(focus, key);
            if (done) {
                gli_window_finish_line(focus, event, done);
                mark_all_seen();
                return;
            }
        }
    }
}

void glk_select_poll(event_t *event)
{
    gli_event_clearevent(event);
    if (gli_resized) {
        handle_resize();
        event->type = evtype_Arrange;
        return;
    }
    timer_due(event);
}

/* A modal one-line prompt on the bottom row, for file names. */
int gli_prompt_line(const char *prompt, char *buf, int buflen)
{
    glui32 edit[256];
    int len = 0, pos = 0, i, n;
    int maxlen = (buflen / 4 < 255) ? buflen / 4 : 255;

    while (1) {
        int cx, cy, show, curx;
        glui32 key;
        gli_windows_render(&cx, &cy, &show);
        gli_draw_overlay(prompt, edit, len, pos, &curx);
        gli_scr_flush(curx, gli_scr_h - 1, TRUE);

        key = gli_read_key(-1);
        if (key == KEY_EOF)
            quit_now();
        if (key == KEY_SIGNAL) {
            if (gli_resized) {
                gli_resized = FALSE;
                gli_scr_measure();
                gli_windows_rearrange();
                gli_scr_invalidate();
            }
            continue;
        }
        if (key == keycode_Escape)
            return FALSE;
        if (key == keycode_Return)
            break;
        gli_edit_buffer(edit, &len, &pos, maxlen, key);
    }

    n = 0;
    for (i = 0; i < len; i++)
        n += gli_encode_utf8(edit[i], buf + n, buflen - 1 - n);
    buf[n] = '\0';
    return TRUE;
}

void glk_exit(void)
{
    if (gli_window_has_output()) {
        int cx, cy, show, curx;
        glui32 key;
        gli_windows_render(&cx, &cy, &show);
        gli_draw_overlay(" [Press any key to exit] ", NULL, 0, 0, &curx);
        gli_scr_flush(0, 0, FALSE);
        do {
            key = gli_read_key(-1);
        } while (key == KEY_SIGNAL);
    }
    gli_term_restore();
    exit(0);
}

/* ---- Dispatch registry ---- */

void gidispatch_set_object_registry(
    gidispatch_rock_t (*regi)(void *obj, glui32 objclass),
    void (*unregi)(void *obj, glui32 objclass, gidispatch_rock_t objrock))
{
    window_t *win;
    stream_t *str;
    fileref_t *fref;

    gli_register_obj = regi;
    gli_unregister_obj = unregi;

    if (gli_register_obj) {
        for (win = glk_window_iterate(NULL, NULL); win;
            win = glk_window_iterate(win, NULL))
            win->disprock = (*gli_register_obj)(win, gidisp_Class_Window);
        for (str = glk_stream_iterate(NULL, NULL); str;
            str = glk_stream_iterate(str, NULL))
            str->disprock = (*gli_register_obj)(str, gidisp_Class_Stream);
        for (fref = glk_fileref_iterate(NULL, NULL); fref;
            fref = glk_fileref_iterate(fref, NULL))
            fref->disprock = (*gli_register_obj)(fref, gidisp_Class_Fileref);
    }
}

void gidispatch_set_retained_registry(
    gidispatch_rock_t (*regi)(void *array, glui32 len, char *typecode),
    void (*unregi)(void *array, glui32 len, char *typecode,
        gidispatch_rock_t objrock))
{
    gli_register_arr = regi;
    gli_unregister_arr = unregi;
}

gidispatch_rock_t gidispatch_get_objrock(void *obj, glui32 objclass)
{
    switch (objclass) {
        case gidisp_Class_Window:
            return ((window_t *)obj)->disprock;
        case gidisp_Class_Stream:
            return ((stream_t *)obj)->disprock;
        case gidisp_Class_Fileref:
            return ((fileref_t *)obj)->disprock;
        default: {
            gidispatch_rock_t dummy;
            dummy.num = 0;
            return dummy;
        }
    }
}

void gidispatch_set_autorestore_registry(
    long (*locatearr)(void *array, glui32 len, char *typecode,
        gidispatch_rock_t objrock, int *elemsizeref),
    gidispatch_rock_t (*restorearr)(long bufkey, glui32 len,
        char *typecode, void **arrayref))
{
    /* No autosave support. */
}

/* No debug console. */
void gidebug_output(char *text)
{
}

void gidebug_pause(void)
{
}
