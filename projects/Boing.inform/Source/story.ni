"Boing" by Anonymous

The story headline is "A demonstration in sixteen colours, give or take sixteen million".

[The world model is ordinary Inform 7. The demo itself is Inform 6 inside Include (- ... -) blocks, because it needs tight loops, arrays, Glulx floating point and direct Glk calls. It draws with the Gargoyle text colour extension (garglk_set_zcolors): each character cell is an upper half block whose foreground is the top pixel and whose background is the bottom pixel. It runs in any interpreter that supports that extension and Glk timers, such as glulxe-ansi or Gargoyle.

Note for anyone editing the Inform 6 below: an Include block ends at the first "-" followed by ")", anywhere, even in a comment. So never decrement a variable just before a closing bracket.]

Chapter 1 - The Room

The Computer Room is a room. "A cramped spare room, lit by a desk lamp. Most of the desk is taken up by an Amiga 1000 and its monitor, with the keyboard slid into the garage under the case. A floppy disk lies beside the mouse."

The desk is a scenery supporter in the Computer Room. The description is "Chipboard, veneered to look like oak, and sagging under the weight of the monitor."

The Amiga is a device on the desk. The printed name is "Amiga 1000". Understand "amiga" or "1000" or "computer" or "monitor" or "case" or "screen" as the Amiga. The description is "A beige Amiga 1000 with its matching monitor. [if the Amiga is switched on]The Workbench screen glows blue, with three icons on it: BOING, INVADERS and BRASS HALLS.[otherwise]The screen is dark.[end if]".

The floppy disk is a thing on the desk. Understand "floppy" or "disk" or "label" as the floppy disk. The description is "A 3.5-inch disk with a hand-written label: 'BOING! / INVADERS / BRASS HALLS - run me'."

The mouse is scenery on the desk. The description is "A two-button mouse, its ball worn smooth."

Instead of switching on the Amiga when the Amiga is switched on, show the Workbench menu.

After switching on the Amiga:
	say "The drive clicks and whirrs, and the Kickstart hand gives way to the Workbench.";
	show the Workbench menu.

Instead of inserting the floppy disk into the Amiga:
	if the Amiga is switched off, try switching on the Amiga;
	otherwise show the Workbench menu.

To show the Workbench menu:
	say "[line break]Three icons sit on the Workbench:[line break]  1. Boing[line break]  2. Invaders[line break]  3. Brass Halls[paragraph break]Press 1, 2 or 3 (any other key to leave them be).[line break]";
	let K be the key pressed;
	if K is 49:
		try running boing;
	otherwise if K is 50:
		try running invaders;
	otherwise if K is 51:
		try running brass;
	otherwise:
		say "You leave the icons where they are."

To decide what number is the key pressed: (- VM_KeyChar() -).

Instead of taking the Amiga, say "It weighs about as much as a small dog and is a great deal less cooperative."

Chapter 2 - The Demo

Running boing is an action applying to nothing. Understand "boing" or "run boing" or "demo" or "run demo" or "play boing" or "double-click boing" or "click boing" as running boing.

Check running boing when the Amiga is switched off:
	say "(first switching on the Amiga)[line break]";
	now the Amiga is switched on.

Carry out running boing:
	let outcome be the result of the Boing demo;
	if outcome is 1:
		say "The ball appears, but in shades of grey: this interpreter can't colour individual characters. (The demo needs the Gargoyle text colour extension. Try glulxe-ansi or Gargoyle.)";
	otherwise if outcome is 2:
		say "The ball sits frozen on the screen: this interpreter has no timer events, so nothing can move.";
	otherwise if outcome is 3:
		say "The monitor flickers, but there isn't room on this screen to open the demo.";
	otherwise:
		say "You press Escape and the ball vanishes, leaving the calm blue of the Workbench."

When play begins:
	say "It is the summer of 1985, and you have finally got your hands on one. Switch it on to see what it can do, or type BOING, INVADERS or BRASS to go straight to a program.[paragraph break]".

To decide what number is the result of the Boing demo: (- BoingDemo() -).

Include (-

Constant BOING_MAXW = 320;
Constant BOING_MAXROWS = 100;
Constant BOING_MAXR = 50;
Constant BOING_SPIN = 96;

Constant BOING_GREY = $AAAAAA;
Constant BOING_PURPLE = $AA00AA;
Constant BOING_SGREY = $666666;
Constant BOING_SPURPLE = $660066;
Constant BOING_RED = $E81010;
Constant BOING_WHITE = $FFFFFF;

Array boing_bg --> 64000;
Array boing_top --> 32000;
Array boing_bot --> 32000;
Array boing_map --> 40804;
Array boing_sz --> 2;

Global boing_win = 0;
Global boing_W = 0;
Global boing_H = 0;
Global boing_rows = 0;
Global boing_tiny = 0;
Global boing_R = 0;
Global boing_D = 0;
Global boing_D2 = 0;
Global boing_sx = 0;
Global boing_sy = 0;
Global boing_x = 0;
Global boing_y = 0;
Global boing_vx = 0;
Global boing_vy = 0;
Global boing_g = 0;
Global boing_vb = 0;
Global boing_ground = 0;
Global boing_top_y = 0;
Global boing_bx = 0;
Global boing_by = 0;
Global boing_pbx = 0;
Global boing_pby = 0;
Global boing_phase = 0;
Global boing_paused = 0;
Global boing_curfg = 0;
Global boing_curbg = 0;

! garglk_set_zcolors(fg, bg): Glk function $1100 of the Gargoyle extension.
[ BoingZ _vararg_count;
	@glk $1100 _vararg_count 0;
	return 0;
];

-).

Include (-

! The background: a grey wall with a purple grid, and a floor whose grid
! lines fan out in perspective. One colour per pixel.
[ BoingBuildBg  x y S ncols left right top floorline nrows span depth scale xw cx c k dk;
	S = boing_H / 12;
	if (S < 4) S = 4;
	cx = boing_W / 2;
	ncols = (boing_W * 78) / (100 * S);
	if (ncols < 2) ncols = 2;
	left = cx - (ncols * S) / 2;
	right = left + ncols * S;
	top = S / 2;
	nrows = ((boing_H * 74) / 100 - top) / S;
	if (nrows < 1) nrows = 1;
	floorline = top + nrows * S;
	span = boing_H - 1 - floorline;
	if (span < 1) span = 1;
	for (y = 0: y < boing_H: y++) {
		for (x = 0: x < boing_W: x++) {
			c = BOING_GREY;
			if (y >= top && y <= floorline) {
				if (x >= left && x <= right) {
					if ((x - left) % S == 0 || (y - top) % S == 0) c = BOING_PURPLE;
				}
			}
			else if (y > floorline) {
				depth = y - floorline;
				scale = 256 + (depth * 160) / span;
				! Divide rounding down (not toward zero), or the two
				! pixels either side of the centre land on the same line.
				xw = (x - cx) * 256;
				if (xw < 0) xw = cx - (scale - 1 - xw) / scale;
				else xw = cx + xw / scale;
				if (xw >= left && xw <= right) {
					if ((xw - left) % S == 0) c = BOING_PURPLE;
					for (k = 1: k <= 3: k++) {
						dk = (span * k * (k + 1)) / 12;
						if (depth == dk) c = BOING_PURPLE;
					}
				}
			}
			boing_bg-->(y * boing_W + x) = c;
		}
	}
];

! The ball map: the ball's bounding square sampled at twice the pixel
! resolution each way (four samples per pixel, for anti-aliasing). Each
! sample is either -1 (outside the disc) or band*4096 + longitude, where
! band is one of 8 latitude bands and longitude runs 0..4095 around the
! tilted spin axis. Drawing a frame then needs only integer arithmetic.
[ BoingBuildMap  dx dy k fx fy d2 fz xr yr lat lon band lonu fR one negone half pi twopi eight f4096 cosT sinT ang t1 t2 r4;
	@numtof 1 one;
	@fsub 0 one negone;
	@numtof 2 t1;
	@fdiv one t1 half;
	@atan one t1;
	@numtof 4 t2;
	@fmul t1 t2 pi;
	@fadd pi pi twopi;
	@numtof 8 eight;
	@numtof 4096 f4096;
	@numtof 9 t1;
	@fdiv pi t1 ang;
	@fsub 0 ang ang;
	@cos ang cosT;
	@sin ang sinT;
	! Sample i sits at pixel offset (2i - 1)/4 - R from the centre, so
	! dividing (2i - 1 - 4R) by 4R gives a coordinate on the unit disc.
	r4 = 4 * boing_R;
	@numtof r4 fR;
	for (dy = 0: dy < boing_D2: dy++) {
		for (dx = 0: dx < boing_D2: dx++) {
			k = dy * boing_D2 + dx;
			boing_map-->k = -1;
			t1 = 2 * dx - 1 - r4;
			@numtof t1 fx;
			@fdiv fx fR fx;
			t1 = 2 * dy - 1 - r4;
			@numtof t1 fy;
			@fdiv fy fR fy;
			@fmul fx fx t1;
			@fmul fy fy t2;
			@fadd t1 t2 d2;
			@jfgt d2 one ?BMOutside;
			@fsub one d2 t1;
			@sqrt t1 fz;
			@fmul fx cosT t1;
			@fmul fy sinT t2;
			@fsub t1 t2 xr;
			@fmul fx sinT t1;
			@fmul fy cosT t2;
			@fadd t1 t2 yr;
			@jfle yr one ?BMOk1;
			yr = one;
			.BMOk1;
			@jfge yr negone ?BMOk2;
			yr = negone;
			.BMOk2;
			@asin yr lat;
			@fdiv lat pi t1;
			@fadd t1 half t1;
			@fmul t1 eight t1;
			@ftonumz t1 band;
			if (band < 0) band = 0;
			if (band > 7) band = 7;
			@atan2 xr fz lon;
			@fdiv lon twopi t1;
			@fadd t1 half t1;
			@fmul t1 f4096 t1;
			@ftonumz t1 lonu;
			boing_map-->k = band * 4096 + (lonu & 4095);
			.BMOutside;
		}
	}
];

-).

Include (-

[ BoingSetup  i n;
	glk_window_get_size(boing_win, boing_sz, boing_sz + 4);
	boing_W = boing_sz-->0;
	boing_rows = boing_sz-->1;
	if (boing_W > BOING_MAXW) boing_W = BOING_MAXW;
	if (boing_rows > BOING_MAXROWS) boing_rows = BOING_MAXROWS;
	boing_tiny = (boing_W < 24 || boing_rows < 8);
	if (boing_tiny) return;
	boing_H = boing_rows * 2;

	boing_R = (boing_H * 24) / 100;
	if (boing_R > boing_W / 6) boing_R = boing_W / 6;
	if (boing_R > BOING_MAXR) boing_R = BOING_MAXR;
	if (boing_R < 3) boing_R = 3;
	boing_D = 2 * boing_R + 1;
	boing_D2 = 2 * boing_D;
	boing_sx = boing_R / 2;
	boing_sy = boing_R / 6;

	BoingBuildBg();
	BoingBuildMap();

	boing_ground = boing_H - 1 - boing_R - boing_H / 40;
	boing_top_y = boing_R + boing_H / 16 + 1;
	n = boing_ground - boing_top_y;
	if (n < 1) n = 1;
	! A bounce lasts 40 frames: 20 up, 20 down.
	boing_g = (n * 256) / 200;
	if (boing_g < 1) boing_g = 1;
	boing_vb = boing_g * 20;
	n = (boing_W * 256) / 110;
	if (boing_vx < 0) boing_vx = 0 - n; else boing_vx = n;

	if (boing_x == 0) {
		boing_x = (boing_R + 1) * 256;
		boing_y = boing_top_y * 256;
		boing_vy = 0;
	}
	n = (boing_W - 1 - boing_R - boing_sx) * 256;
	if (boing_x > n) boing_x = n;
	if (boing_x < boing_R * 256) boing_x = boing_R * 256;
	if (boing_y > boing_ground * 256) boing_y = boing_ground * 256;
	boing_bx = boing_x / 256;
	boing_by = boing_y / 256;
	boing_pbx = boing_bx;
	boing_pby = boing_by;

	n = boing_W * boing_rows;
	for (i = 0: i < n: i++) {
		boing_top-->i = -1;
		boing_bot-->i = -1;
	}
	boing_curfg = -1;
	boing_curbg = -1;
];

[ BoingStep  lo hi;
	boing_x = boing_x + boing_vx;
	lo = boing_R * 256;
	hi = (boing_W - 1 - boing_R - boing_sx) * 256;
	if (boing_x < lo) { boing_x = lo + (lo - boing_x); boing_vx = 0 - boing_vx; }
	if (boing_x > hi) { boing_x = hi - (boing_x - hi); boing_vx = 0 - boing_vx; }
	boing_vy = boing_vy + boing_g;
	boing_y = boing_y + boing_vy;
	lo = boing_ground * 256;
	if (boing_y > lo) { boing_y = lo - (boing_y - lo); boing_vy = 0 - boing_vb; }
	! The ball turns the way it travels.
	if (boing_vx > 0) boing_phase = (boing_phase - BOING_SPIN) & 4095;
	else boing_phase = (boing_phase + BOING_SPIN) & 4095;
	boing_bx = boing_x / 256;
	boing_by = boing_y / 256;
];

! The colour of one pixel. The background (darkened where the shadow
! falls) is blended with the ball's four samples, so the ball's edge and
! the borders between its squares are anti-aliased.
[ BoingPix x y  dx dy c k m nin nred n;
	dx = x - boing_bx + boing_R;
	dy = y - boing_by + boing_R;
	c = boing_bg-->(y * boing_W + x);
	k = dx - boing_sx;
	m = dy - boing_sy;
	if (k >= 0 && k < boing_D && m >= 0 && m < boing_D) {
		if (boing_map-->((2 * m + 1) * boing_D2 + 2 * k + 1) >= 0) {
			if (c == BOING_GREY) c = BOING_SGREY;
			else c = BOING_SPURPLE;
		}
	}
	if (dx < 0 || dx >= boing_D || dy < 0 || dy >= boing_D) return c;
	k = (2 * dy) * boing_D2 + 2 * dx;
	m = boing_map-->k;
	if (m >= 0) { nin++; nred = nred + BoingRed(m); }
	m = boing_map-->(k + 1);
	if (m >= 0) { nin++; nred = nred + BoingRed(m); }
	k = k + boing_D2;
	m = boing_map-->k;
	if (m >= 0) { nin++; nred = nred + BoingRed(m); }
	m = boing_map-->(k + 1);
	if (m >= 0) { nin++; nred = nred + BoingRed(m); }
	if (nin == 0) return c;
	if (nin == 4) {
		if (nred == 4) return BOING_RED;
		if (nred == 0) return BOING_WHITE;
	}
	n = 4 - nin;
	nin = nin - nred;
	! Now nred, nin (white) and n (background) samples add up to 4.
	return BoingMix(nred, nin, n, c);
];

! 1 if a ball sample is on a red square at the current spin, else 0.
[ BoingRed m;
	return ((m / 4096) + ((m & 4095) + boing_phase) / 256) & 1;
];

[ BoingMix nred nwhite nbg c  r g b;
	r = (nred * ((BOING_RED / 65536) & 255) + nwhite * 255
		+ nbg * ((c / 65536) & 255)) / 4;
	g = (nred * ((BOING_RED / 256) & 255) + nwhite * 255
		+ nbg * ((c / 256) & 255)) / 4;
	b = (nred * (BOING_RED & 255) + nwhite * 255 + nbg * (c & 255)) / 4;
	return r * 65536 + g * 256 + b;
];

! Redraw the cells that changed. Each cell is an upper half block: the
! foreground colour is the top pixel, the background the bottom pixel.
[ BoingDraw full  x0 x1 y0 y1 r c idx top bot need;
	if (boing_tiny) return;
	glk_set_window(boing_win);
	if (full) {
		x0 = 0; x1 = boing_W - 1;
		y0 = 0; y1 = boing_H - 1;
	}
	else {
		x0 = boing_bx; if (boing_pbx < x0) x0 = boing_pbx;
		x1 = boing_bx; if (boing_pbx > x1) x1 = boing_pbx;
		y0 = boing_by; if (boing_pby < y0) y0 = boing_pby;
		y1 = boing_by; if (boing_pby > y1) y1 = boing_pby;
		x0 = x0 - boing_R; x1 = x1 + boing_R + boing_sx;
		y0 = y0 - boing_R; y1 = y1 + boing_R + boing_sy;
		if (x0 < 0) x0 = 0;
		if (x1 > boing_W - 1) x1 = boing_W - 1;
		if (y0 < 0) y0 = 0;
		if (y1 > boing_H - 1) y1 = boing_H - 1;
	}
	for (r = y0 / 2: r <= y1 / 2: r++) {
		need = 1;
		for (c = x0: c <= x1: c++) {
			top = BoingPix(c, 2 * r);
			bot = BoingPix(c, 2 * r + 1);
			idx = r * boing_W + c;
			if (boing_top-->idx == top && boing_bot-->idx == bot) {
				need = 1;
				continue;
			}
			if (need) {
				glk_window_move_cursor(boing_win, c, r);
				need = 0;
			}
			if (top ~= boing_curfg || bot ~= boing_curbg) {
				BoingZ(top, bot);
				boing_curfg = top;
				boing_curbg = bot;
			}
			glk_put_char_uni($2580);
			boing_top-->idx = top;
			boing_bot-->idx = bot;
		}
	}
	boing_pbx = boing_bx;
	boing_pby = boing_by;
	glk_set_window(gg_mainwin);
];

[ BoingCaption;
	if (gg_statuswin == 0) return;
	glk_set_window(gg_statuswin);
	glk_window_clear(gg_statuswin);
	glk_window_move_cursor(gg_statuswin, 1, 0);
	print "BOING!    Space: pause    Q or Esc: back to the room";
	glk_set_window(gg_mainwin);
];

! Returns 0 when the player quits the demo, 1 without the colour
! extension, 2 without timers, 3 if the window cannot be opened.
[ BoingDemo  done key ev;
	if (glk_gestalt($1100, 0) == 0) return 1;
	if (glk_gestalt(gestalt_Timer, 0) == 0) return 2;

	! Inform asks for reversed grid windows (for the status line). The
	! demo wants its colours as given, so it turns that off while its own
	! window opens.
	glk_stylehint_set(wintype_TextGrid, style_Normal, stylehint_ReverseColor, 0);
	boing_win = glk_window_open(gg_mainwin, winmethod_Above + winmethod_Proportional,
		100, wintype_TextGrid, 1066);
	glk_stylehint_set(wintype_TextGrid, style_Normal, stylehint_ReverseColor, 1);
	if (boing_win == 0) return 3;

	boing_paused = 0;
	BoingCaption();
	BoingSetup();
	BoingDraw(1);
	glk_request_char_event(boing_win);
	glk_request_timer_events(33);

	while (~~done) {
		glk_select(gg_event);
		ev = gg_event-->0;
		if (ev == evtype_Timer) {
			if (~~boing_paused) {
				BoingStep();
				BoingDraw(0);
			}
		}
		else if (ev == evtype_CharInput) {
			key = gg_event-->2;
			if (key == 'q' or 'Q' or -8) done = 1;
			else {
				if (key == ' ') boing_paused = ~~boing_paused;
				glk_request_char_event(boing_win);
			}
		}
		else if (ev == evtype_Arrange) {
			BoingSetup();
			BoingDraw(1);
			BoingCaption();
		}
	}

	glk_request_timer_events(0);
	glk_window_close(boing_win, 0);
	boing_win = 0;
	return 0;
];

-).

Chapter 3 - Invaders

[An original game in the fixed-shooter genre: rows of enemies march back and forth and drop lower, and the player's cannon shoots them from below, sheltering behind asteroids. The enemies, the art and the colours are this game's own.]

Running invaders is an action applying to nothing. Understand "invaders" or "run invaders" or "play invaders" or "double-click invaders" or "click invaders" as running invaders.

Check running invaders when the Amiga is switched off:
	say "(first switching on the Amiga)[line break]";
	now the Amiga is switched on.

Carry out running invaders:
	let outcome be the result of the Invaders game;
	if outcome is -1:
		say "The screen stays grey: this interpreter can't colour individual characters. (INVADERS needs the Gargoyle text colour extension. Try glulxe-ansi or Gargoyle.)";
	otherwise if outcome is -2:
		say "Nothing moves: this interpreter has no timer events.";
	otherwise if outcome is -3:
		say "The monitor flickers, but there isn't room on this screen to open the game.";
	otherwise if outcome is -4:
		say "The playfield needs a screen at least 80 columns wide and 27 rows tall. Make the window bigger and try again.";
	otherwise:
		say "You quit INVADERS with a score of [outcome]. Best this session: [Invaders high score]."

To decide what number is the result of the Invaders game: (- InvadersGame() -).
To decide what number is the Invaders high score: (- inv_hiscore -).

Include (-

Constant INV_LW = 80;
Constant INV_LH = 52;
Constant INV_NPIX = 4160;
Constant INV_PY = 46;
Constant INV_ROCKY = 39;

Constant INV_BORDER = $000000;
Constant INV_GROUND = $2A3A5A;
Constant INV_STAR = $8C8CC0;
Constant INV_STAR2 = $FFFFFF;
Constant INV_COL_A = $FF5CD6;
Constant INV_COL_B = $4FD8FF;
Constant INV_COL_C = $9CFF57;
Constant INV_SHIP = $FFD23F;
Constant INV_SHOT = $FFFFFF;
Constant INV_BOLT1 = $FF5A2A;
Constant INV_BOLT2 = $FFC040;
Constant INV_ROCK1 = $8A6E4B;
Constant INV_ROCK2 = $6E5538;
Constant INV_BOOM = $FFE08A;

Array inv_fb --> 4160;
Array inv_prev --> 4160;
Array inv_bg --> 4160;
Array inv_rock -> 4160;
Array inv_dminx --> 52;
Array inv_dmaxx --> 52;
Array inv_alive -> 28;
Array inv_ebx --> 4;
Array inv_eby --> 4;
Array inv_xx --> 6;
Array inv_xy --> 6;
Array inv_xt --> 6;

! Sprites: rows of 7 bits, most significant bit on the left. Enemies have
! two animation frames of 5 rows each.
Array inv_spr_a --> 8 28 54 28 34  8 28 54 28 65;
Array inv_spr_b --> 65 99 62 20 34  0 65 127 54 20;
Array inv_spr_c --> 28 62 107 62 85  28 62 85 62 42;
Array inv_spr_ship --> 8 28 127 107;
Array inv_spr_boom --> 73 42 99 42 73;
! An asteroid, 9 bits wide.
Array inv_rockshape --> 120 254 511 255 124;

Global inv_win = 0;
Global inv_cols = 0;
Global inv_rows = 0;
Global inv_s = 0;
Global inv_ox = 0;
Global inv_oy = 0;
Global inv_tiny = 0;
Global inv_px = 0;
Global inv_move = 0;
Global inv_movet = 0;
Global inv_bx = 0;
Global inv_by = -1;
Global inv_fx = 0;
Global inv_fy = 0;
Global inv_dir = 1;
Global inv_step = 0;
Global inv_frame = 0;
Global inv_count = 0;
Global inv_score = 0;
Global inv_hiscore = 0;
Global inv_lives = 0;
Global inv_wave = 0;
Global inv_state = 0;
Global inv_stimer = 0;
Global inv_paused = 0;
Global inv_capdirty = 0;
Global inv_tick = 0;

-).

Include (-

! ---- Setup ----

[ InvSetupScreen  i n a b;
	glk_window_get_size(inv_win, boing_sz, boing_sz + 4);
	inv_cols = boing_sz-->0;
	inv_rows = boing_sz-->1;
	if (inv_cols > BOING_MAXW) inv_cols = BOING_MAXW;
	if (inv_rows > BOING_MAXROWS) inv_rows = BOING_MAXROWS;
	a = inv_cols / INV_LW;
	b = (inv_rows * 2) / INV_LH;
	if (b < a) a = b;
	inv_s = a;
	inv_tiny = (inv_s < 1);
	if (inv_tiny) return;
	inv_ox = (inv_cols - INV_LW * inv_s) / 2;
	inv_oy = (inv_rows * 2 - INV_LH * inv_s) / 2;
	n = inv_cols * inv_rows;
	for (i = 0: i < n: i++) {
		boing_top-->i = -1;
		boing_bot-->i = -1;
	}
	for (i = 0: i < INV_NPIX: i++) inv_prev-->i = -1;
	boing_curfg = -1;
	boing_curbg = -1;
];

[ InvBuildBg  x y r g b i;
	for (y = 0: y < INV_LH: y++) {
		r = 5 + (11 * y) / INV_LH;
		g = 5 + (7 * y) / INV_LH;
		b = 26 + (14 * y) / INV_LH;
		for (x = 0: x < INV_LW: x++)
			inv_bg-->(y * INV_LW + x) = r * 65536 + g * 256 + b;
	}
	for (i = 0: i < 45: i++) {
		x = random(INV_LW) - 1;
		y = random(INV_PY - 4) - 1;
		if (i % 5 == 0) inv_bg-->(y * INV_LW + x) = INV_STAR2;
		else inv_bg-->(y * INV_LW + x) = INV_STAR;
	}
	for (x = 0: x < INV_LW: x++) inv_bg-->(51 * INV_LW + x) = INV_GROUND;
];

[ InvBuildRocks  i k r c bits x0;
	for (i = 0: i < INV_NPIX: i++) inv_rock->i = 0;
	for (k = 0: k < 4: k++) {
		x0 = 9 + k * 19;
		for (r = 0: r < 5: r++) {
			bits = inv_rockshape-->r;
			for (c = 0: c < 9: c++) {
				if (InvBit(bits, 8 - c))
					inv_rock->((INV_ROCKY + r) * INV_LW + x0 + c) = 1;
			}
		}
	}
];

[ InvBit bits n  v;
	@ushiftr bits n v;
	return v & 1;
];

[ InvNewWave  i;
	for (i = 0: i < 28: i++) inv_alive->i = 1;
	inv_count = 28;
	inv_fx = 6;
	inv_fy = 3 + (inv_wave - 1) * 2;
	if (inv_fy > 13) inv_fy = 13;
	inv_dir = 1;
	inv_frame = 0;
	inv_step = InvInterval();
	inv_by = -1;
	for (i = 0: i < 4: i++) inv_eby-->i = -1;
	for (i = 0: i < 6: i++) inv_xt-->i = 0;
	inv_px = 36;
	inv_movet = 0;
	inv_state = 0;
	InvBuildRocks();
	inv_capdirty = 1;
];

[ InvNewGame;
	inv_score = 0;
	inv_lives = 3;
	inv_wave = 1;
	InvNewWave();
];

[ InvInterval  n;
	n = 1 + (inv_count * 14) / 28 - (inv_wave - 1);
	if (n < 1) n = 1;
	return n;
];

-).

Include (-

! ---- Game logic ----

[ InvBoom x y  i;
	for (i = 0: i < 6: i++) {
		if (inv_xt-->i == 0) {
			inv_xx-->i = x;
			inv_xy-->i = y;
			inv_xt-->i = 8;
			return;
		}
	}
];

[ InvCrater x y  dx dy k;
	for (dy = -1: dy <= 1: dy++) {
		for (dx = -1: dx <= 1: dx++) {
			if (x + dx >= 0 && x + dx < INV_LW && y + dy >= 0 && y + dy < INV_LH) {
				if (dx == 0 || dy == 0 || random(2) == 1) {
					k = (y + dy) * INV_LW + x + dx;
					inv_rock->k = 0;
				}
			}
		}
	}
];

[ InvRockAt x y;
	if (x < 0 || x >= INV_LW || y < 0 || y >= INV_LH) rfalse;
	return inv_rock->(y * INV_LW + x);
];

[ InvAddScore n;
	inv_score = inv_score + n;
	if (inv_score > inv_hiscore) inv_hiscore = inv_score;
	inv_capdirty = 1;
];

[ InvShotHits  r c ex ey i;
	! Rocks.
	for (i = 0: i < 3: i++) {
		if (InvRockAt(inv_bx, inv_by + i)) {
			InvCrater(inv_bx, inv_by + i);
			inv_by = -1;
			return;
		}
	}
	! Enemy bolts.
	for (i = 0: i < 4: i++) {
		if (inv_eby-->i >= 0 && inv_ebx-->i == inv_bx
			&& inv_eby-->i + 2 >= inv_by && inv_eby-->i <= inv_by + 2) {
			inv_eby-->i = -1;
			inv_by = -1;
			InvAddScore(5);
			return;
		}
	}
	! Enemies.
	for (r = 0: r < 4: r++) {
		for (c = 0: c < 7: c++) {
			if (inv_alive->(r * 7 + c) == 0) continue;
			ex = inv_fx + c * 10;
			ey = inv_fy + r * 7;
			if (inv_bx >= ex && inv_bx <= ex + 6 && inv_by <= ey + 4 && inv_by + 2 >= ey) {
				inv_alive->(r * 7 + c) = 0;
				inv_count--;
				inv_by = -1;
				InvBoom(ex, ey);
				if (r == 0) InvAddScore(30);
				else if (r < 3) InvAddScore(20);
				else InvAddScore(10);
				if (inv_count == 0) {
					inv_state = 2;
					inv_stimer = 45;
				}
				return;
			}
		}
	}
];

[ InvMarch  r c minc maxc maxr ex ey x y;
	minc = 7; maxc = -1; maxr = -1;
	for (r = 0: r < 4: r++) {
		for (c = 0: c < 7: c++) {
			if (inv_alive->(r * 7 + c)) {
				if (c < minc) minc = c;
				if (c > maxc) maxc = c;
				if (r > maxr) maxr = r;
			}
		}
	}
	if (maxc < 0) return;
	if ((inv_dir > 0 && inv_fx + maxc * 10 + 6 + 2 > INV_LW - 1)
		|| (inv_dir < 0 && inv_fx + minc * 10 - 2 < 0)) {
		inv_dir = 0 - inv_dir;
		inv_fy = inv_fy + 2;
	}
	else inv_fx = inv_fx + inv_dir * 2;
	inv_frame = 1 - inv_frame;
	! Enemies grind through any asteroid they touch.
	for (r = 0: r < 4: r++) {
		for (c = 0: c < 7: c++) {
			if (inv_alive->(r * 7 + c) == 0) continue;
			ex = inv_fx + c * 10;
			ey = inv_fy + r * 7;
			if (ey + 4 < INV_ROCKY) continue;
			for (y = ey: y <= ey + 4: y++)
				for (x = ex: x <= ex + 6: x++)
					if (InvRockAt(x, y)) inv_rock->(y * INV_LW + x) = 0;
		}
	}
	if (inv_fy + maxr * 7 + 4 >= INV_PY) {
		! They have landed.
		inv_lives = 0;
		InvBoom(inv_px, INV_PY - 1);
		inv_state = 1;
		inv_stimer = 50;
		inv_capdirty = 1;
	}
];

[ InvEnemyFire  i slot c r tries;
	slot = -1;
	for (i = 0: i < 4: i++) if (inv_eby-->i < 0) slot = i;
	if (slot < 0) return;
	if (random(100) > 3 + inv_wave) return;
	for (tries = 0: tries < 7: tries++) {
		c = random(7) - 1;
		for (r = 3: r >= 0: r = r - 1) {
			if (inv_alive->(r * 7 + c)) {
				inv_ebx-->slot = inv_fx + c * 10 + 3;
				inv_eby-->slot = inv_fy + r * 7 + 5;
				return;
			}
		}
	}
];

[ InvMoveBolts  i x y k speed;
	speed = 1;
	if (inv_wave > 3 && inv_tick % 2 == 0) speed = 2;
	for (i = 0: i < 4: i++) {
		y = inv_eby-->i;
		if (y < 0) continue;
		x = inv_ebx-->i;
		for (k = 0: k < speed: k++) {
			y++;
			if (InvRockAt(x, y + 2)) {
				InvCrater(x, y + 2);
				y = -1;
				break;
			}
			if (inv_state == 0 && x >= inv_px && x <= inv_px + 6
				&& y + 2 >= INV_PY + 1 && y <= INV_PY + 3) {
				y = -1;
				inv_lives--;
				InvBoom(inv_px, INV_PY - 1);
				inv_state = 1;
				inv_stimer = 50;
				inv_capdirty = 1;
				break;
			}
			if (y + 2 >= INV_LH - 1) {
				y = -1;
				break;
			}
		}
		inv_eby-->i = y;
	}
];

[ InvTick  i;
	inv_tick++;
	for (i = 0: i < 6: i++) if (inv_xt-->i > 0) inv_xt-->i = inv_xt-->i - 1;
	if (inv_state == 3) return;
	if (inv_state == 1) {
		InvMoveBolts();
		inv_stimer--;
		if (inv_stimer <= 0) {
			if (inv_lives <= 0) {
				inv_state = 3;
			}
			else {
				inv_state = 0;
				inv_px = 36;
				for (i = 0: i < 4: i++) inv_eby-->i = -1;
			}
			inv_capdirty = 1;
		}
		return;
	}
	if (inv_state == 2) {
		inv_stimer--;
		if (inv_stimer <= 0) {
			inv_wave++;
			InvNewWave();
		}
		return;
	}
	if (inv_movet > 0) {
		inv_px = inv_px + inv_move;
		inv_movet--;
		if (inv_px < 0) inv_px = 0;
		if (inv_px > INV_LW - 7) inv_px = INV_LW - 7;
	}
	if (inv_by >= 0) {
		inv_by = inv_by - 2;
		if (inv_by < 0) inv_by = -1;
		else InvShotHits();
	}
	if (inv_state ~= 0) return;
	inv_step--;
	if (inv_step <= 0) {
		InvMarch();
		inv_step = InvInterval();
	}
	if (inv_state ~= 0) return;
	InvEnemyFire();
	InvMoveBolts();
];

[ InvKey key;
	if (inv_state == 3) {
		if (key == 'r' or 'R') {
			InvNewGame();
			for (key = 0: key < INV_NPIX: key++) inv_prev-->key = -1;
		}
		return;
	}
	if (key == 'p' or 'P') {
		inv_paused = ~~inv_paused;
		inv_capdirty = 1;
		return;
	}
	if (inv_paused) return;
	if (key == -2 or 'a' or 'A' or ',') {
		inv_move = -1;
		inv_movet = 4;
		if (inv_px > 0) inv_px--;
	}
	else if (key == -3 or 'd' or 'D' or '.') {
		inv_move = 1;
		inv_movet = 4;
		if (inv_px < INV_LW - 7) inv_px++;
	}
	else if (key == ' ' or -4 or 'w' or 'W') {
		if (inv_state == 0 && inv_by < 0) {
			inv_bx = inv_px + 3;
			inv_by = INV_PY - 3;
		}
	}
];

-).

Include (-

! ---- Drawing ----

[ InvPlot x y c;
	if (x < 0 || x >= INV_LW || y < 0 || y >= INV_LH) return;
	inv_fb-->(y * INV_LW + x) = c;
];

[ InvSprite arr base h x y col  r c bits;
	for (r = 0: r < h: r++) {
		bits = arr-->(base + r);
		for (c = 0: c < 7: c++)
			if (InvBit(bits, 6 - c)) InvPlot(x + c, y + r, col);
	}
];

[ InvCompose  i r c x y col arr;
	for (i = 0: i < INV_NPIX: i++) {
		if (inv_rock->i) {
			if (((i / INV_LW) + i) & 1) inv_fb-->i = INV_ROCK1;
			else inv_fb-->i = INV_ROCK2;
		}
		else inv_fb-->i = inv_bg-->i;
	}
	for (r = 0: r < 4: r++) {
		if (r == 0) { arr = inv_spr_a; col = INV_COL_A; }
		else if (r < 3) { arr = inv_spr_b; col = INV_COL_B; }
		else { arr = inv_spr_c; col = INV_COL_C; }
		for (c = 0: c < 7: c++) {
			if (inv_alive->(r * 7 + c))
				InvSprite(arr, inv_frame * 5, 5, inv_fx + c * 10, inv_fy + r * 7, col);
		}
	}
	for (i = 0: i < 6: i++)
		if (inv_xt-->i > 0)
			InvSprite(inv_spr_boom, 0, 5, inv_xx-->i, inv_xy-->i, INV_BOOM);
	if (inv_state == 0 || (inv_state == 2))
		InvSprite(inv_spr_ship, 0, 4, inv_px, INV_PY, INV_SHIP);
	if (inv_by >= 0)
		for (i = 0: i < 3: i++) InvPlot(inv_bx, inv_by + i, INV_SHOT);
	for (i = 0: i < 4: i++) {
		y = inv_eby-->i;
		if (y < 0) continue;
		x = inv_ebx-->i;
		if ((y + inv_tick) & 1) { col = INV_BOLT1; c = INV_BOLT2; }
		else { col = INV_BOLT2; c = INV_BOLT1; }
		InvPlot(x, y, col);
		InvPlot(x + (((y / 2) & 1) * 2) - 1, y + 1, c);
		InvPlot(x, y + 2, col);
	}
];

! Map the logical playfield onto cells (scaled by inv_s and centred) and
! redraw only the cells whose colours changed, in rows whose pixels
! changed since the last frame.
[ InvDraw full  lx ly k r c py ly0 ly1 x0 x1 top bot idx need a b;
	if (inv_tiny) return;
	for (ly = 0: ly < INV_LH: ly++) {
		inv_dminx-->ly = INV_LW;
		inv_dmaxx-->ly = -1;
		for (lx = 0: lx < INV_LW: lx++) {
			k = ly * INV_LW + lx;
			if (inv_fb-->k ~= inv_prev-->k) {
				inv_prev-->k = inv_fb-->k;
				if (lx < inv_dminx-->ly) inv_dminx-->ly = lx;
				inv_dmaxx-->ly = lx;
			}
		}
	}
	glk_set_window(inv_win);
	for (r = 0: r < inv_rows: r++) {
		py = 2 * r - inv_oy;
		ly0 = -1;
		ly1 = -1;
		if (py >= 0 && py < INV_LH * inv_s) ly0 = py / inv_s;
		py++;
		if (py >= 0 && py < INV_LH * inv_s) ly1 = py / inv_s;
		if (full) {
			x0 = 0;
			x1 = inv_cols - 1;
		}
		else {
			a = INV_LW;
			b = -1;
			if (ly0 >= 0) { a = inv_dminx-->ly0; b = inv_dmaxx-->ly0; }
			if (ly1 >= 0) {
				if (inv_dminx-->ly1 < a) a = inv_dminx-->ly1;
				if (inv_dmaxx-->ly1 > b) b = inv_dmaxx-->ly1;
			}
			if (b < 0) continue;
			x0 = inv_ox + a * inv_s;
			x1 = inv_ox + (b + 1) * inv_s - 1;
		}
		need = 1;
		for (c = x0: c <= x1: c++) {
			lx = c - inv_ox;
			if (lx < 0 || lx >= INV_LW * inv_s) {
				top = INV_BORDER;
				bot = INV_BORDER;
			}
			else {
				lx = lx / inv_s;
				if (ly0 >= 0) top = inv_fb-->(ly0 * INV_LW + lx);
				else top = INV_BORDER;
				if (ly1 >= 0) bot = inv_fb-->(ly1 * INV_LW + lx);
				else bot = INV_BORDER;
			}
			idx = r * inv_cols + c;
			if (boing_top-->idx == top && boing_bot-->idx == bot) {
				need = 1;
				continue;
			}
			if (need) {
				glk_window_move_cursor(inv_win, c, r);
				need = 0;
			}
			if (top ~= boing_curfg || bot ~= boing_curbg) {
				BoingZ(top, bot);
				boing_curfg = top;
				boing_curbg = bot;
			}
			glk_put_char_uni($2580);
			boing_top-->idx = top;
			boing_bot-->idx = bot;
		}
	}
	glk_set_window(gg_mainwin);
];

[ InvNum n;
	if (n < 10000) print "0";
	if (n < 1000) print "0";
	if (n < 100) print "0";
	if (n < 10) print "0";
	print n;
];

[ InvCaption;
	inv_capdirty = 0;
	if (gg_statuswin == 0) return;
	glk_set_window(gg_statuswin);
	glk_window_clear(gg_statuswin);
	glk_window_move_cursor(gg_statuswin, 1, 0);
	! Kept within 79 columns, the smallest screen the game runs on.
	print "INVADERS  Score ";
	InvNum(inv_score);
	print " Hi ";
	InvNum(inv_hiscore);
	print " Lives ", inv_lives, " Wave ", inv_wave, "   ";
	if (inv_state == 3) print "GAME OVER  R:again  Q:quit";
	else if (inv_paused) print "PAUSED  P:resume";
	else if (inv_state == 2) print "WAVE CLEARED!";
	else print "Arrows+Space  P:pause  Q:quit";
	glk_set_window(gg_mainwin);
];

! Returns the final score, or -1 without the colour extension, -2 without
! timers, -3 if the window cannot be opened, -4 if the screen is too small.
[ InvadersGame  done key ev;
	if (glk_gestalt($1100, 0) == 0) return -1;
	if (glk_gestalt(gestalt_Timer, 0) == 0) return -2;

	glk_stylehint_set(wintype_TextGrid, style_Normal, stylehint_ReverseColor, 0);
	inv_win = glk_window_open(gg_mainwin, winmethod_Above + winmethod_Proportional,
		100, wintype_TextGrid, 1067);
	glk_stylehint_set(wintype_TextGrid, style_Normal, stylehint_ReverseColor, 1);
	if (inv_win == 0) return -3;

	InvSetupScreen();
	if (inv_tiny) {
		glk_window_close(inv_win, 0);
		inv_win = 0;
		return -4;
	}
	inv_paused = 0;
	InvBuildBg();
	InvNewGame();
	InvCaption();
	InvCompose();
	InvDraw(1);
	glk_request_char_event(inv_win);
	glk_request_timer_events(33);

	while (~~done) {
		glk_select(gg_event);
		ev = gg_event-->0;
		if (ev == evtype_Timer) {
			if (~~(inv_paused || inv_tiny)) {
				InvTick();
				InvCompose();
				InvDraw(0);
			}
			if (inv_capdirty) InvCaption();
		}
		else if (ev == evtype_CharInput) {
			key = gg_event-->2;
			if (key == 'q' or 'Q' or -8) done = 1;
			else {
				InvKey(key);
				if (inv_capdirty) InvCaption();
				glk_request_char_event(inv_win);
			}
		}
		else if (ev == evtype_Arrange) {
			InvSetupScreen();
			if (~~inv_tiny) {
				InvCompose();
				InvDraw(1);
			}
			InvCaption();
		}
	}

	glk_request_timer_events(0);
	glk_window_close(inv_win, 0);
	inv_win = 0;
	return inv_score;
];

-).

Chapter 4 - Brass Halls

[The game itself is an extension generated from projects/brass-halls: see make_extension.py there.]

Include Brass Halls by Anonymous.
