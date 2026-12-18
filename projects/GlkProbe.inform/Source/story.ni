"Glk Probe" by Anonymous

[Probes what the Glk library under the running interpreter can render: Unicode half-blocks, colour style hints, Gargoyle's per-text RGB extension, timers and single-key input.]

The Probe Room is a room. "A bare room for testing the display. The picture above is drawn in a text grid window. Type QUIT to leave."

When play begins: run the glk probe.

To run the glk probe: (- ProbeGlk(); -).

Include (-

Array probe_res --> 1;
Global probe_win = 0;

[ ProbeColour st fg bg;
	glk_stylehint_set(4, st, 7, fg);   ! wintype_TextGrid, stylehint_TextColor
	glk_stylehint_set(4, st, 8, bg);   ! stylehint_BackColor
];

[ ProbeRow st label  i;
	glk_set_style(st);
	print (string) label;
	for (i = 0: i < 12: i++) glk_put_char_uni($2580);
	for (i = 0: i < 4: i++) glk_put_char_uni(' ');
	glk_set_style(0);
];

[ ProbeGarglkRow  i fg bg;
	! A 48-cell red/blue gradient: top pixel in fg, bottom pixel in bg.
	for (i = 0: i < 48: i++) {
		fg = (i * 5) * $10000;
		bg = i * 5;
		@copy bg sp; @copy fg sp;
		@glk $1100 2 0;    ! garglk_set_zcolors(fg, bg)
		glk_put_char_uni($2580);
	}
	fg = -2; bg = -2;     ! zcolor_Default
	@copy bg sp; @copy fg sp;
	@glk $1100 2 0;
];

[ ProbeGestalt label sel arg;
	print (string) label, ": ", glk_gestalt(sel, arg), "^";
];

[ ProbeGlk  st garg;
	! Eleven styles, each asked for its own fg/bg pair before the grid opens.
	ProbeColour(0, $FFFFFF, $000000);
	ProbeColour(1, $FF0000, $000080);
	ProbeColour(2, $00FF00, $800000);
	ProbeColour(3, $0000FF, $FFFF00);
	ProbeColour(4, $FFFF00, $0000FF);
	ProbeColour(5, $FF00FF, $008000);
	ProbeColour(6, $00FFFF, $800080);
	ProbeColour(7, $FF8000, $004040);
	ProbeColour(8, $8080FF, $402000);
	ProbeColour(9, $FF0000, $00FF00);
	ProbeColour(10, $0000FF, $FF0000);

	garg = glk_gestalt($1100, 0);   ! gestalt_GarglkText

	probe_win = glk_window_open(gg_mainwin, $12, 10, 4, 999);  ! Above|Fixed, 10 rows, TextGrid
	if (probe_win) {
		glk_set_window(probe_win);
		glk_window_move_cursor(probe_win, 0, 0);
		print "Shapes: ";
		glk_put_char_uni($2580); glk_put_char_uni($2584); glk_put_char_uni($2588);
		glk_put_char_uni($258C); glk_put_char_uni($2590); glk_put_char_uni(' ');
		glk_put_char_uni($2591); glk_put_char_uni($2592); glk_put_char_uni($2593);
		glk_window_move_cursor(probe_win, 0, 1);
		ProbeRow(0, "norm "); ProbeRow(1, "emph "); ProbeRow(2, "pref ");
		glk_window_move_cursor(probe_win, 0, 2);
		ProbeRow(3, "head "); ProbeRow(4, "subh "); ProbeRow(5, "alrt ");
		glk_window_move_cursor(probe_win, 0, 3);
		ProbeRow(6, "note "); ProbeRow(7, "bloq "); ProbeRow(8, "inpt ");
		glk_window_move_cursor(probe_win, 0, 4);
		ProbeRow(9, "usr1 "); ProbeRow(10, "usr2 ");
		glk_window_move_cursor(probe_win, 0, 6);
		if (garg) { print "RGB:  "; ProbeGarglkRow(); }
		else print "RGB:  (no Gargoyle colour extension)";
		glk_set_window(gg_mainwin);
	}

	print "^[Glk probe]^";
	if (probe_win == 0) print "Could not open a text grid window.^";
	ProbeGestalt("Glk version (hex shown as decimal)", 0, 0);
	ProbeGestalt("Unicode", 15, 0);
	ProbeGestalt("Can print U+2580 (0 no, 1 approx, 2 exact)", 3, $2580);
	ProbeGestalt("Single-key input", 1, 0);
	ProbeGestalt("Timer events", 5, 0);
	ProbeGestalt("Graphics windows", 6, 0);
	ProbeGestalt("Gargoyle RGB text extension", $1100, 0);
	if (probe_win) {
		for (st = 1: st <= 10: st = st + 9) {
			probe_res-->0 = -1;
			print "Style ", st, " text colour measurable: ", glk_style_measure(probe_win, st, 7, probe_res);
			print ", value $", (Hex) probe_res-->0, "^";
		}
		print "Styles 0 and 1 distinguishable in grid: ", glk_style_distinguish(probe_win, 0, 1), "^";
	}
];

[ Hex n  i d;
	for (i = 28: i >= 0: i = i - 4) {
		@ushiftr n i d;
		d = d & $F;
		if (d < 10) print d; else print (char) ('A' + d - 10);
	}
];

-).

Test me with "look".
