/* aggestal.c: gestalt for AnsiGlk. */

#include <stdio.h>
#include "glk.h"
#include "ansiglk.h"

#define gestalt_GarglkText (0x1100)

glui32 glk_gestalt(glui32 id, glui32 val)
{
    return glk_gestalt_ext(id, val, NULL, 0);
}

glui32 glk_gestalt_ext(glui32 id, glui32 val, glui32 *arr, glui32 arrlen)
{
    switch (id) {
        case gestalt_Version:
            return 0x00000705;

        case gestalt_LineInput:
            return (val >= 32 && val < 0x110000 && !(val >= 0x7F && val < 0xA0));

        case gestalt_CharInput:
            if (val >= 32 && val < 0x110000 && !(val >= 0x7F && val < 0xA0))
                return TRUE;
            if (val >= keycode_Func12 && val != keycode_Unknown)
                return TRUE;
            return FALSE;

        case gestalt_CharOutput:
            if (arr && arrlen >= 1)
                arr[0] = 1;
            if (val >= 32 && val < 0x110000 && !(val >= 0x7F && val < 0xA0))
                return gestalt_CharOutput_ExactPrint;
            return gestalt_CharOutput_CannotPrint;

        case gestalt_Timer:
            return TRUE;

        case gestalt_Unicode:
            return TRUE;

        case gestalt_UnicodeNorm:
#ifdef GLK_MODULE_UNICODE_NORM
            return TRUE;
#else
            return FALSE;
#endif

        case gestalt_LineInputEcho:
            return TRUE;

        case gestalt_LineTerminators:
            return TRUE;

        case gestalt_LineTerminatorKey:
            return (val == keycode_Escape
                || (val >= keycode_Func12 && val <= keycode_Func1));

        case gestalt_DateTime:
            return TRUE;

        case gestalt_ResourceStream:
            return TRUE;

        case gestalt_GarglkText:
            return TRUE;

        default:
            return 0;
    }
}
