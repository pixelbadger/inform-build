# AnsiGlk: a truecolor ANSI terminal Glk library, plus a Glulxe built on it.
# Object files go in obj/; the outputs are libansiglk.a and glulxe-ansi.

CC = cc
CFLAGS = -O2 -g -Wall -Wno-unused-function

# The Glulxe source (unmodified) from the Inform checkout. Override with
#   make GLULXE_SRC=/path/to/glulxe
# to use another copy, such as https://github.com/erkyrath/glulxe.
GLULXE_SRC = ../inform/inform6/Tests/Assistants/dumb-glulx/glulxe

LIB = libansiglk.a
LIB_SRCS = agscreen.c agwindow.c agevent.c aggestal.c main.c \
  cgfref.c cgstream.c cgschan.c cgdate.c cgunicod.c cgblorb.c \
  gi_dispa.c gi_blorb.c gi_debug.c
LIB_OBJS = $(addprefix obj/,$(LIB_SRCS:.c=.o))
HEADERS = glk.h glkstart.h ansiglk.h gi_dispa.h gi_blorb.h gi_debug.h

GLULXE_SRCS = main.c files.c vm.c exec.c funcs.c operand.c string.c glkop.c \
  heap.c serial.c search.c accel.c float.c gestalt.c osdepend.c \
  profile.c debugger.c unixstrt.c unixautosave.c
GLULXE_OBJS = $(addprefix obj/glulxe/,$(GLULXE_SRCS:.c=.o))

all: glulxe-ansi

glulxe-ansi: $(GLULXE_OBJS) $(LIB)
	$(CC) -o $@ $(GLULXE_OBJS) $(LIB) -lm

$(LIB): $(LIB_OBJS)
	rm -f $@
	ar rcs $@ $(LIB_OBJS)

obj/%.o: %.c $(HEADERS) | obj
	$(CC) $(CFLAGS) -c -o $@ $<
obj/cgunicod.o: cgunigen.c

obj/glulxe/%.o: $(GLULXE_SRC)/%.c $(HEADERS) | obj/glulxe
	$(CC) -O2 -g -Wno-unused -DOS_UNIX -I. -c -o $@ $<

$(GLULXE_SRC)/%.c:
	@echo "Missing Glulxe source in $(GLULXE_SRC)." >&2
	@echo "Run 'make toolchain' (or scripts/bootstrap-toolchain.sh fetch) at the top level first." >&2
	@false

obj obj/glulxe:
	mkdir -p $@

clean:
	rm -rf obj $(LIB) glulxe-ansi glulxe-obj *.o

.PHONY: all clean
