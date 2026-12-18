/* agscreen.c: terminal control for AnsiGlk.

   Owns the tty: raw mode, the alternate screen, signal handling, a cell
   framebuffer that is diffed against what the terminal already shows and
   written out as truecolor SGR inside a synchronized update, and
   decoding of keyboard escape sequences into Glk keycodes.

   Built with Emscripten (__EMSCRIPTEN__), the tty is replaced by a
   JavaScript terminal: output goes to Module.agWrite, the size comes from
   Module.agCols/agRows, and waiting for input is an asynchronous call to
   Module.agWaitInput (which needs -sASYNCIFY). See web/app.js.
*/

#define _DEFAULT_SOURCE
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <errno.h>
#include <signal.h>
#include <unistd.h>
#include <fcntl.h>
#include <termios.h>
#include <sys/ioctl.h>
#include <sys/select.h>
#include <sys/time.h>
#include "glk.h"
#include "ansiglk.h"

#ifdef __EMSCRIPTEN__
#include <emscripten.h>

/* Bytes to the terminal. Copied, because the terminal may parse later. */
EM_JS(void, js_term_write, (const char *s, int n), {
    Module.agWrite(HEAPU8.slice(s, s + n));
});
EM_JS(int, js_term_cols, (void), { return Module.agCols(); });
EM_JS(int, js_term_rows, (void), { return Module.agRows(); });
/* Wait up to timeout_ms (-1: forever). Resolves to 1 when input is
   queued, 2 on resize, 0 on timeout. */
EM_ASYNC_JS(int, js_wait_input, (int timeout_ms), {
    return await Module.agWaitInput(timeout_ms);
});
/* Move up to max queued input bytes into buf; returns the count. */
EM_JS(int, js_read_input, (unsigned char *buf, int max), {
    var bytes = Module.agTakeInput(max);
    HEAPU8.set(bytes, buf);
    return bytes.length;
});
#endif

int gli_scr_w = 80;
int gli_scr_h = 24;
volatile int gli_resized = FALSE;

#ifndef __EMSCRIPTEN__
static struct termios orig_tio;
#endif
static volatile sig_atomic_t tty_active = FALSE;
static int sigpipe_fds[2] = { -1, -1 };

static cell_t *front = NULL;  /* what the terminal shows */
static cell_t *back = NULL;   /* what we want it to show */
static int alloc_w = 0, alloc_h = 0;
static int need_full = TRUE;

static char *obuf = NULL;
static size_t olen = 0, ocap = 0;

/* ---- Output buffer ---- */

static void out_bytes(const char *s, size_t n)
{
    if (olen + n > ocap) {
        size_t ncap = ocap ? ocap * 2 : 65536;
        while (ncap < olen + n)
            ncap *= 2;
        obuf = realloc(obuf, ncap);
        ocap = ncap;
    }
    memcpy(obuf + olen, s, n);
    olen += n;
}

static void out_str(const char *s)
{
    out_bytes(s, strlen(s));
}

static void write_all(int fd, const char *s, size_t n)
{
#ifdef __EMSCRIPTEN__
    (void)fd;
    if (n)
        js_term_write(s, (int)n);
    return;
#endif
    while (n) {
        ssize_t r = write(fd, s, n);
        if (r < 0) {
            if (errno == EINTR || errno == EAGAIN)
                continue;
            return;
        }
        s += r;
        n -= r;
    }
}

static void out_flush(void)
{
    write_all(1, obuf, olen);
    olen = 0;
}

static void out_utf8(glui32 ch)
{
    char buf[4];
    int n;
    if (ch < 0x80) {
        buf[0] = ch;
        n = 1;
    }
    else if (ch < 0x800) {
        buf[0] = 0xC0 | (ch >> 6);
        buf[1] = 0x80 | (ch & 0x3F);
        n = 2;
    }
    else if (ch < 0x10000) {
        buf[0] = 0xE0 | (ch >> 12);
        buf[1] = 0x80 | ((ch >> 6) & 0x3F);
        buf[2] = 0x80 | (ch & 0x3F);
        n = 3;
    }
    else {
        buf[0] = 0xF0 | ((ch >> 18) & 0x07);
        buf[1] = 0x80 | ((ch >> 12) & 0x3F);
        buf[2] = 0x80 | ((ch >> 6) & 0x3F);
        buf[3] = 0x80 | (ch & 0x3F);
        n = 4;
    }
    out_bytes(buf, n);
}

/* ---- Terminal mode and signals ---- */

static const char *restore_seq = "\033[0m\033[?25h\033[?7h\033[?1049l";

/* Async-signal-safe. */
static void raw_restore(void)
{
    if (!tty_active)
        return;
    tty_active = FALSE;
    write_all(1, restore_seq, strlen(restore_seq));
#ifndef __EMSCRIPTEN__
    tcsetattr(0, TCSANOW, &orig_tio);
#endif
}

static void raw_enter(void)
{
#ifndef __EMSCRIPTEN__
    struct termios raw = orig_tio;
    raw.c_iflag &= ~(IXON | ICRNL | INLCR | IGNCR | ISTRIP | BRKINT | PARMRK);
    raw.c_lflag &= ~(ICANON | ECHO | IEXTEN);
    raw.c_cc[VMIN] = 1;
    raw.c_cc[VTIME] = 0;
    tcsetattr(0, TCSANOW, &raw);
#endif
    tty_active = TRUE;
    const char *enter = "\033[?1049h\033[?7l\033[?25l\033[0m\033[H\033[2J";
    write_all(1, enter, strlen(enter));
    need_full = TRUE;
}

static void wake_select(void)
{
    if (sigpipe_fds[1] >= 0) {
        char c = 'x';
        ssize_t r = write(sigpipe_fds[1], &c, 1);
        (void)r;
    }
}

static void on_winch(int sig)
{
    (void)sig;
    gli_resized = TRUE;
    wake_select();
}

static void on_fatal(int sig)
{
    raw_restore();
    signal(sig, SIG_DFL);
    raise(sig);
}

static void on_tstp(int sig)
{
    (void)sig;
    raw_restore();
    signal(SIGTSTP, SIG_DFL);
    raise(SIGTSTP);
}

static void on_cont(int sig)
{
    (void)sig;
    signal(SIGTSTP, on_tstp);
    raw_enter();
    gli_resized = TRUE;
    wake_select();
}

int gli_term_init(void)
{
#ifdef __EMSCRIPTEN__
    gli_scr_measure();
    raw_enter();
    return TRUE;
#else
    struct sigaction sa;
    int sigs[] = { SIGINT, SIGTERM, SIGHUP, SIGQUIT, SIGSEGV, SIGABRT,
        SIGBUS, SIGFPE, SIGILL, 0 };
    int i;

    if (!isatty(0) || !isatty(1))
        return FALSE;
    if (tcgetattr(0, &orig_tio) != 0)
        return FALSE;

    if (pipe(sigpipe_fds) == 0) {
        fcntl(sigpipe_fds[0], F_SETFL, O_NONBLOCK);
        fcntl(sigpipe_fds[1], F_SETFL, O_NONBLOCK);
    }

    memset(&sa, 0, sizeof(sa));
    sigemptyset(&sa.sa_mask);
    sa.sa_handler = on_winch;
    sigaction(SIGWINCH, &sa, NULL);
    sa.sa_handler = on_fatal;
    sa.sa_flags = SA_RESETHAND;
    for (i = 0; sigs[i]; i++)
        sigaction(sigs[i], &sa, NULL);
    signal(SIGTSTP, on_tstp);
    signal(SIGCONT, on_cont);

    atexit(gli_term_restore);
    gli_scr_measure();
    raw_enter();
    return TRUE;
#endif
}

void gli_term_restore(void)
{
    if (olen)
        out_flush();
    raw_restore();
}

void gli_scr_measure(void)
{
#ifdef __EMSCRIPTEN__
    int c = js_term_cols(), r = js_term_rows();
    if (c > 0 && r > 0) {
        gli_scr_w = c;
        gli_scr_h = r;
    }
#else
    struct winsize ws;
    if (ioctl(1, TIOCGWINSZ, &ws) == 0 && ws.ws_col > 0 && ws.ws_row > 0) {
        gli_scr_w = ws.ws_col;
        gli_scr_h = ws.ws_row;
    }
#endif
    if (gli_scr_w < 10)
        gli_scr_w = 10;
    if (gli_scr_h < 3)
        gli_scr_h = 3;
}

void gli_scr_invalidate(void)
{
    need_full = TRUE;
}

/* ---- Framebuffer ---- */

void gli_scr_begin(void)
{
    int i, n;
    if (alloc_w != gli_scr_w || alloc_h != gli_scr_h) {
        free(front);
        free(back);
        alloc_w = gli_scr_w;
        alloc_h = gli_scr_h;
        n = alloc_w * alloc_h;
        front = calloc(n, sizeof(cell_t));
        back = calloc(n, sizeof(cell_t));
        need_full = TRUE;
    }
    n = alloc_w * alloc_h;
    for (i = 0; i < n; i++) {
        back[i].ch = ' ';
        back[i].fg = COL_DEFAULT;
        back[i].bg = COL_DEFAULT;
        back[i].attr = 0;
    }
}

void gli_scr_put(int x, int y, glui32 ch, glui32 fg, glui32 bg, int attr)
{
    cell_t *c;
    if (x < 0 || y < 0 || x >= alloc_w || y >= alloc_h)
        return;
    if (ch < 0x20 || (ch >= 0x7F && ch < 0xA0))
        ch = ' ';
    c = &back[y * alloc_w + x];
    c->ch = ch;
    c->fg = fg;
    c->bg = bg;
    c->attr = attr;
}

static void sgr_colour(char *buf, int isbg, glui32 col)
{
    if (col == COL_DEFAULT)
        sprintf(buf, isbg ? ";49" : ";39");
    else
        sprintf(buf, isbg ? ";48;2;%u;%u;%u" : ";38;2;%u;%u;%u",
            (col >> 16) & 0xFF, (col >> 8) & 0xFF, col & 0xFF);
}

static int last_curx = -2, last_cury = -2, last_show = -1;

void gli_scr_flush(int curx, int cury, int showcursor)
{
    int x, y, cx = -1, cy = -1;
    int have_sgr = FALSE;
    glui32 sfg = 0, sbg = 0;
    int sattr = 0;
    char tmp[64];

    if (!front)
        gli_scr_begin();

    /* Nothing to do if no cell and no cursor state has changed. */
    if (!need_full && showcursor == last_show
        && (!showcursor || (curx == last_curx && cury == last_cury))
        && !memcmp(front, back, sizeof(cell_t) * alloc_w * alloc_h))
        return;
    last_show = showcursor;
    last_curx = curx;
    last_cury = cury;

    out_str("\033[?2026h\033[?25l");
    if (need_full) {
        out_str("\033[0m\033[2J");
        for (x = 0; x < alloc_w * alloc_h; x++)
            front[x].ch = 0xFFFFFFFF;
        need_full = FALSE;
    }

    for (y = 0; y < alloc_h; y++) {
        for (x = 0; x < alloc_w; x++) {
            cell_t *b = &back[y * alloc_w + x];
            cell_t *f = &front[y * alloc_w + x];
            if (b->ch == f->ch && b->fg == f->fg && b->bg == f->bg
                && b->attr == f->attr)
                continue;
            if (cx != x || cy != y) {
                sprintf(tmp, "\033[%d;%dH", y + 1, x + 1);
                out_str(tmp);
            }
            if (!have_sgr || b->attr != sattr) {
                out_str("\033[0");
                if (b->attr & ATTR_BOLD) out_str(";1");
                if (b->attr & ATTR_ITALIC) out_str(";3");
                if (b->attr & ATTR_UNDER) out_str(";4");
                if (b->attr & ATTR_REVERSE) out_str(";7");
                sgr_colour(tmp, FALSE, b->fg);
                out_str(tmp);
                sgr_colour(tmp, TRUE, b->bg);
                out_str(tmp);
                out_str("m");
            }
            else if (b->fg != sfg || b->bg != sbg) {
                out_str("\033[");
                tmp[0] = '\0';
                if (b->fg != sfg) {
                    sgr_colour(tmp, FALSE, b->fg);
                    out_str(tmp + 1);
                }
                if (b->bg != sbg) {
                    sgr_colour(tmp, TRUE, b->bg);
                    out_str((b->fg != sfg) ? tmp : tmp + 1);
                }
                out_str("m");
            }
            have_sgr = TRUE;
            sfg = b->fg;
            sbg = b->bg;
            sattr = b->attr;
            out_utf8(b->ch);
            *f = *b;
            cx = x + 1;
            cy = y;
        }
    }

    if (showcursor && curx >= 0 && cury >= 0) {
        if (curx >= alloc_w)
            curx = alloc_w - 1;
        sprintf(tmp, "\033[%d;%dH\033[?25h", cury + 1, curx + 1);
        out_str(tmp);
    }
    out_str("\033[?2026l");
    out_flush();
}

/* ---- Keyboard input ---- */

static unsigned char ibuf[512];
static int ilen = 0;

static void ibuf_drop(int n)
{
    memmove(ibuf, ibuf + n, ilen - n);
    ilen -= n;
}

/* Wait up to timeout_ms (-1 forever) for input. Returns 1 if bytes were
   read, 0 on timeout, -1 on EOF, 2 if woken by a signal. */
static int fill_input(int timeout_ms)
{
#ifdef __EMSCRIPTEN__
    int r = js_wait_input(timeout_ms);
    if (r == 2) {
        gli_resized = TRUE;
        return 2;
    }
    if (r == 1) {
        int n = js_read_input(ibuf + ilen, (int)sizeof(ibuf) - ilen);
        ilen += n;
        return n > 0 ? 1 : 0;
    }
    return 0;
#else
    fd_set rfds;
    struct timeval tv, *tvp = NULL;
    int maxfd = 0, r;

    FD_ZERO(&rfds);
    FD_SET(0, &rfds);
    if (sigpipe_fds[0] >= 0) {
        FD_SET(sigpipe_fds[0], &rfds);
        maxfd = sigpipe_fds[0];
    }
    if (timeout_ms >= 0) {
        tv.tv_sec = timeout_ms / 1000;
        tv.tv_usec = (timeout_ms % 1000) * 1000;
        tvp = &tv;
    }
    r = select(maxfd + 1, &rfds, NULL, NULL, tvp);
    if (r < 0)
        return (errno == EINTR) ? 2 : -1;
    if (r == 0)
        return 0;
    if (sigpipe_fds[0] >= 0 && FD_ISSET(sigpipe_fds[0], &rfds)) {
        char junk[64];
        while (read(sigpipe_fds[0], junk, sizeof(junk)) > 0) { }
        if (!FD_ISSET(0, &rfds))
            return 2;
    }
    if (FD_ISSET(0, &rfds)) {
        ssize_t n = read(0, ibuf + ilen, sizeof(ibuf) - ilen);
        if (n == 0)
            return -1;
        if (n < 0)
            return (errno == EINTR) ? 2 : -1;
        ilen += n;
        return 1;
    }
    return 2;
#endif
}

static glui32 csi_tilde(int n)
{
    switch (n) {
        case 1: case 7: return keycode_Home;
        case 4: case 8: return keycode_End;
        case 3: return KEY_FDEL;
        case 5: return keycode_PageUp;
        case 6: return keycode_PageDown;
        case 11: return keycode_Func1;
        case 12: return keycode_Func2;
        case 13: return keycode_Func3;
        case 14: return keycode_Func4;
        case 15: return keycode_Func5;
        case 17: return keycode_Func6;
        case 18: return keycode_Func7;
        case 19: return keycode_Func8;
        case 20: return keycode_Func9;
        case 21: return keycode_Func10;
        case 23: return keycode_Func11;
        case 24: return keycode_Func12;
    }
    return keycode_Unknown;
}

static glui32 final_key(unsigned char c)
{
    switch (c) {
        case 'A': return keycode_Up;
        case 'B': return keycode_Down;
        case 'C': return keycode_Right;
        case 'D': return keycode_Left;
        case 'H': return keycode_Home;
        case 'F': return keycode_End;
        case 'P': return keycode_Func1;
        case 'Q': return keycode_Func2;
        case 'R': return keycode_Func3;
        case 'S': return keycode_Func4;
        case 'Z': return keycode_Tab;
    }
    return keycode_Unknown;
}

/* Try to decode one key from ibuf. Returns KEY_NONE if more bytes are
   needed. If 'force' is set, an incomplete escape sequence is resolved
   as a bare Escape. */
static glui32 parse_key(int force)
{
    unsigned char c;
    int i, n;

    if (ilen == 0)
        return KEY_NONE;
    c = ibuf[0];

    if (c == 0x1B) {
        if (ilen == 1) {
            if (!force)
                return KEY_NONE;
            ibuf_drop(1);
            return keycode_Escape;
        }
        if (ibuf[1] == '[') {
            for (i = 2; i < ilen; i++) {
                if (ibuf[i] >= 0x40 && ibuf[i] <= 0x7E)
                    break;
            }
            if (i >= ilen) {
                if (!force)
                    return KEY_NONE;
                ibuf_drop(ilen);
                return keycode_Escape;
            }
            {
                unsigned char fin = ibuf[i];
                glui32 key;
                n = atoi((char *)ibuf + 2);
                if (fin == '~')
                    key = csi_tilde(n);
                else
                    key = final_key(fin);
                ibuf_drop(i + 1);
                return key;
            }
        }
        if (ibuf[1] == 'O') {
            glui32 key;
            if (ilen < 3) {
                if (!force)
                    return KEY_NONE;
                ibuf_drop(ilen);
                return keycode_Escape;
            }
            key = final_key(ibuf[2]);
            ibuf_drop(3);
            return key;
        }
        /* Alt+key or a lone Escape followed by typing. */
        ibuf_drop(1);
        return keycode_Escape;
    }

    if (c == '\r' || c == '\n') {
        ibuf_drop(1);
        /* Swallow the LF of a CRLF pair. */
        if (c == '\r' && ilen && ibuf[0] == '\n')
            ibuf_drop(1);
        return keycode_Return;
    }
    if (c == 0x7F || c == 0x08) {
        ibuf_drop(1);
        return keycode_Delete;
    }
    if (c == '\t') {
        ibuf_drop(1);
        return keycode_Tab;
    }
    if (c < 0x20) {
        ibuf_drop(1);
        switch (c) {
            case 0x01: return keycode_Home;    /* ^A */
            case 0x02: return keycode_Left;    /* ^B */
            case 0x04: return KEY_FDEL;        /* ^D */
            case 0x05: return keycode_End;     /* ^E */
            case 0x06: return keycode_Right;   /* ^F */
            case 0x0B: return KEY_KILLEOL;     /* ^K */
            case 0x0C: return KEY_REDRAW;      /* ^L */
            case 0x0E: return keycode_Down;    /* ^N */
            case 0x10: return keycode_Up;      /* ^P */
            case 0x15: return KEY_KILLLINE;    /* ^U */
        }
        return keycode_Unknown;
    }
    if (c < 0x80) {
        ibuf_drop(1);
        return c;
    }

    /* UTF-8 */
    if ((c & 0xE0) == 0xC0) n = 2;
    else if ((c & 0xF0) == 0xE0) n = 3;
    else if ((c & 0xF8) == 0xF0) n = 4;
    else {
        ibuf_drop(1);
        return keycode_Unknown;
    }
    if (ilen < n) {
        if (!force)
            return KEY_NONE;
        ibuf_drop(ilen);
        return keycode_Unknown;
    }
    {
        glui32 val = c & (0x7F >> n);
        for (i = 1; i < n; i++) {
            if ((ibuf[i] & 0xC0) != 0x80) {
                ibuf_drop(i);
                return keycode_Unknown;
            }
            val = (val << 6) | (ibuf[i] & 0x3F);
        }
        ibuf_drop(n);
        return val;
    }
}

/* Read one key, waiting at most timeout_ms (-1 = forever). Returns a key,
   KEY_TIMEOUT, KEY_SIGNAL or KEY_EOF. */
glui32 gli_read_key(int timeout_ms)
{
    glui32 key;
    int r;

    key = parse_key(FALSE);
    if (key != KEY_NONE)
        return key;

    while (1) {
        if (ilen > 0) {
            /* Partial sequence: give it a moment to complete. */
            r = fill_input(30);
            if (r == 0) {
                return parse_key(TRUE);
            }
        }
        else {
            r = fill_input(timeout_ms);
            if (r == 0)
                return KEY_TIMEOUT;
        }
        if (r < 0)
            return KEY_EOF;
        if (r == 2)
            return KEY_SIGNAL;
        key = parse_key(FALSE);
        if (key != KEY_NONE)
            return key;
    }
}
