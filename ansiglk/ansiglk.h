#ifndef ANSIGLK_H
#define ANSIGLK_H

/* ansiglk.h: private header for AnsiGlk, a Glk library that draws to a
   truecolor ANSI terminal.

   The stream, fileref, Unicode, blorb and dispatch code is CheapGlk 1.0.6
   by Andrew Plotkin (see LICENSE). The window, screen, input and event
   code is new. Implements Glk API 0.7.5 plus the Gargoyle text colour
   extension (garglk_set_zcolors and friends).
*/

#define LIBRARY_VERSION "0.1.0"

#include "gi_dispa.h"
#include "gi_debug.h"

#ifndef TRUE
#define TRUE 1
#endif
#ifndef FALSE
#define FALSE 0
#endif
#ifndef NULL
#define NULL 0
#endif

/* Library warnings go to $ANSIGLK_LOG if set; never to the screen. */
extern void gli_warning(const char *msg);
#define gli_strict_warning(msg) gli_warning(msg)

#define gli_debugger (0)

/* Unused by AnsiGlk but referenced by the inherited CheapGlk code. */
extern int gli_utf8output, gli_utf8input;

extern gidispatch_rock_t (*gli_register_obj)(void *obj, glui32 objclass);
extern void (*gli_unregister_obj)(void *obj, glui32 objclass,
    gidispatch_rock_t objrock);
extern gidispatch_rock_t (*gli_register_arr)(void *array, glui32 len,
    char *typecode);
extern void (*gli_unregister_arr)(void *array, glui32 len, char *typecode,
    gidispatch_rock_t objrock);

typedef struct glk_window_struct window_t;
typedef struct glk_stream_struct stream_t;
typedef struct glk_fileref_struct fileref_t;

#define MAGIC_WINDOW_NUM (9876)
#define MAGIC_STREAM_NUM (8769)
#define MAGIC_FILEREF_NUM (7698)

/* ---- Colours and cells ---- */

/* A screen colour is 0xRRGGBB, or COL_DEFAULT for the terminal's own
   default foreground/background (SGR 39/49). */
#define COL_DEFAULT (0xFFFFFFFFU)

/* Gargoyle zcolor values (as glui32). */
#define ZC_DEFAULT ((glui32)-1)
#define ZC_CURRENT ((glui32)-2)

#define ATTR_BOLD    (1)
#define ATTR_ITALIC  (2)
#define ATTR_UNDER   (4)
#define ATTR_REVERSE (8)

/* One terminal cell in the framebuffer. */
typedef struct cell_struct {
    glui32 ch;
    glui32 fg, bg;
    unsigned char attr;
} cell_t;

/* One stored character in a window: the style plus any Gargoyle colour
   override (ZC_DEFAULT = none) and reverse flag. */
typedef struct tchar_struct {
    glui32 ch;
    glui32 zfg, zbg;
    unsigned char style;
    unsigned char rev;
} tchar_t;

/* A style as resolved for display. */
typedef struct styleres_struct {
    glui32 fg, bg;      /* COL_DEFAULT if not hinted */
    int attr;           /* ATTR_* */
} styleres_t;

typedef struct grect_struct {
    int left, top, right, bottom;
} grect_t;

/* A logical line (paragraph) in a text buffer window. */
typedef struct bline_struct {
    tchar_t *chars;
    int len, cap;
    int cache_w, cache_rows;
} bline_t;

struct glk_window_struct {
    glui32 magicnum;
    glui32 rock;
    gidispatch_rock_t disprock;

    glui32 type;
    window_t *parent;
    grect_t bbox;

    stream_t *str;      /* the window stream. */
    stream_t *echostr;  /* the window's echo stream, if any. */

    /* Current output attributes. */
    glui32 style;
    glui32 zfg, zbg;
    int rev;
    styleres_t styles[style_NUMSTYLES];

    /* Input requests. */
    int line_request;
    int line_request_uni;
    int char_request;
    int char_request_uni;
    void *linebuf;
    glui32 linebuflen;
    gidispatch_rock_t inarrayrock;
    glui32 *edit;       /* line being edited */
    int editlen, editpos;
    int echo_line;      /* echo line input when done (default TRUE) */
    glui32 *terminators;
    int numterminators;
    unsigned long reqseq; /* order of the last input request */

    /* Pair windows. */
    window_t *child1, *child2;
    glui32 dir;         /* winmethod_Left etc */
    glui32 division;    /* winmethod_Fixed or winmethod_Proportional */
    glui32 size;
    window_t *key;
    int vertical, backward;

    /* Text buffer windows. */
    bline_t *lines;
    int numlines, linesalloc;
    int unseen;         /* index of the first line not yet seen */
    int scroll;         /* rows scrolled back from the bottom */
    int more;           /* paging through unseen output */

    /* Text grid windows. */
    tchar_t *grid;
    int gw, gh;
    int curx, cury;

    window_t *next, *prev; /* list of all windows */
};

#define strtype_File (1)
#define strtype_Window (2)
#define strtype_Memory (3)
#define strtype_Resource (4)

struct glk_stream_struct {
    glui32 magicnum;
    glui32 rock;

    int type;
    int unicode;

    glui32 readcount, writecount;
    int readable, writable;

    window_t *win;

    FILE *file;
    glui32 lastop;

    int isbinary;

    unsigned char *buf;
    unsigned char *bufptr;
    unsigned char *bufend;
    unsigned char *bufeof;
    glui32 *ubuf;
    glui32 *ubufptr;
    glui32 *ubufend;
    glui32 *ubufeof;
    glui32 buflen;
    gidispatch_rock_t arrayrock;

    gidispatch_rock_t disprock;
    stream_t *next, *prev;
};

struct glk_fileref_struct {
    glui32 magicnum;
    glui32 rock;

    char *filename;
    int filetype;
    int textmode;

    gidispatch_rock_t disprock;
    fileref_t *next, *prev;
};

typedef glui32 gli_case_block_t[2];
typedef glui32 gli_case_special_t[3];
typedef glui32 gli_decomp_block_t[2];

/* ---- Inherited CheapGlk internals ---- */

extern stream_t *gli_new_stream(int type, int readable, int writable,
    glui32 rock);
extern void gli_delete_stream(stream_t *str);
extern strid_t gli_stream_open_pathname(char *pathname, int writemode,
    int textmode, glui32 rock);
extern void gli_stream_set_current(stream_t *str);
extern void gli_stream_fill_result(stream_t *str,
    stream_result_t *result);
extern void gli_stream_echo_line(stream_t *str, char *buf, glui32 len);
extern void gli_stream_echo_line_uni(stream_t *str, glui32 *buf, glui32 len);

extern fileref_t *gli_new_fileref(char *filename, glui32 usage,
    glui32 rock);
extern void gli_delete_fileref(fileref_t *fref);

extern void gli_putchar_utf8(glui32 val, FILE *fl);
extern int gli_encode_utf8(glui32 val, char *buf, int len);
extern glui32 gli_parse_utf8(unsigned char *buf, glui32 buflen,
    glui32 *out, glui32 outlen);

/* ---- Screen (agscreen.c) ---- */

extern int gli_scr_w, gli_scr_h;
extern volatile int gli_resized;
extern int gli_term_init(void);
extern void gli_term_restore(void);
extern void gli_scr_measure(void);
extern void gli_scr_begin(void);
extern void gli_scr_put(int x, int y, glui32 ch, glui32 fg, glui32 bg,
    int attr);
extern void gli_scr_flush(int curx, int cury, int showcursor);
extern void gli_scr_invalidate(void);

/* Keys: Glk keycodes, Unicode characters, or these internal codes. */
#define KEY_NONE     (0xFFFF0000U)
#define KEY_FDEL     (0xFFFF0001U)  /* forward delete */
#define KEY_KILLLINE (0xFFFF0002U)
#define KEY_KILLEOL  (0xFFFF0003U)
#define KEY_REDRAW   (0xFFFF0004U)
#define KEY_EOF      (0xFFFF0005U)
#define KEY_SIGNAL   (0xFFFF0006U)  /* woken by a signal (resize etc) */
#define KEY_TIMEOUT  (0xFFFF0007U)

extern glui32 gli_read_key(int timeout_ms);

/* ---- Windows (agwindow.c) ---- */

extern window_t *gli_rootwin;
extern void gli_window_put_char(window_t *win, glui32 ch);
extern void gli_window_set_style(window_t *win, glui32 val);
extern void gli_windows_unechostream(stream_t *str);
extern void gli_windows_rearrange(void);
extern void gli_windows_render(int *curx, int *cury, int *showcursor);
extern window_t *gli_focus_window(void);
extern int gli_window_edit_key(window_t *win, glui32 key);
extern void gli_window_finish_line(window_t *win, event_t *ev,
    glui32 termkey);
extern int gli_buffer_rows_unseen(window_t *win);
extern void gli_buffer_mark_seen(window_t *win);
extern void gli_buffer_scroll(window_t *win, int delta);
extern int gli_window_has_output(void);
extern unsigned long gli_reqcounter;

/* An overlay line drawn over the bottom screen row (prompts, MORE). */
extern void gli_draw_overlay(const char *text, glui32 *edit, int editlen,
    int editpos, int *curx);

/* ---- Events (agevent.c) ---- */

extern int gli_prompt_line(const char *prompt, char *buf, int buflen);

/* ---- Gargoyle extension ---- */

extern void garglk_set_zcolors(glui32 fg, glui32 bg);
extern void garglk_set_zcolors_stream(strid_t str, glui32 fg, glui32 bg);
extern void garglk_set_reversevideo(glui32 reverse);
extern void garglk_set_reversevideo_stream(strid_t str, glui32 reverse);

#define gli_event_clearevent(evp)  \
    ((evp)->type = evtype_None,    \
    (evp)->win = NULL,    \
    (evp)->val1 = 0,   \
    (evp)->val2 = 0)

#define UTF8_DECODE_INLINE(chptr, eofcond, nextch, val0, val1, val2, val3)  ( \
    (eofcond ? 0 : ( \
        (((val0=nextch) < 0x80) ? (*chptr=val0, 1) : ( \
            (eofcond ? 0 : ( \
                (((val1=nextch) & 0xC0) != 0x80) ? 0 : ( \
                    (((val0 & 0xE0) == 0xC0) ? (*chptr=((val0 & 0x1F) << 6) | (val1 & 0x3F), 1) : ( \
                        (eofcond ? 0 : ( \
                            (((val2=nextch) & 0xC0) != 0x80) ? 0 : ( \
                                (((val0 & 0xF0) == 0xE0) ? (*chptr=(((val0 & 0xF)<<12)  & 0x0000F000) | (((val1 & 0x3F)<<6) & 0x00000FC0) | (((val2 & 0x3F))    & 0x0000003F), 1) : ( \
                                    (((val0 & 0xF0) != 0xF0 || eofcond) ? 0 : (\
                                        (((val3=nextch) & 0xC0) != 0x80) ? 0 : (*chptr=(((val0 & 0x7)<<18)   & 0x1C0000) | (((val1 & 0x3F)<<12) & 0x03F000) | (((val2 & 0x3F)<<6)  & 0x000FC0) | (((val3 & 0x3F))     & 0x00003F), 1) \
                                        )) \
                                    )) \
                                )) \
                            )) \
                        )) \
                )) \
            )) \
        )) \
    )

#endif /* ANSIGLK_H */
