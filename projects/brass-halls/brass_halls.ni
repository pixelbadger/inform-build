Chapter 4 - Brass Halls

[An original first-person raycasting shooter. The player is the last maintenance warden of a derelict clockwork fortress, clearing rogue automatons ("clankers") from three floors with a rivet gun. The levels, enemies, textures and weapon are this game's own, all generated in code. The floor maps live in maps.py, which checks them and generates the BrFloor routines placed at @@MAPS@@ below. This extension relies on the Amiga and on Boing's Inform 6 drawing support (BoingZ, boing_top, boing_bot, boing_sz, boing_curfg, boing_curbg, BOING_MAXW, BOING_MAXROWS) from the Boing story.]

Running brass is an action applying to nothing. Understand "brass" or "brass halls" or "run brass" or "run brass halls" or "play brass" or "play brass halls" or "click brass" or "double-click brass" as running brass.

Check running brass when the Amiga is switched off:
	say "(first switching on the Amiga)[line break]";
	now the Amiga is switched on.

Carry out running brass:
	let outcome be the result of the Brass Halls game;
	if outcome is -1:
		say "The screen stays grey: this interpreter can't colour individual characters. (BRASS HALLS needs the Gargoyle text colour extension. Try glulxe-ansi or Gargoyle.)";
	otherwise if outcome is -2:
		say "Nothing moves: this interpreter has no timer events.";
	otherwise if outcome is -3:
		say "The monitor flickers, but there isn't room on this screen to open the game.";
	otherwise if outcome is -4:
		say "BRASS HALLS needs a screen at least 48 columns wide and 16 rows tall. Make the window bigger and try again.";
	otherwise if outcome is 3:
		say "The last lift rattles to a halt at the top of the Halls. It is quiet up here now. ([Brass kills] clankers scrapped.)";
	otherwise:
		say "You power down BRASS HALLS, having cleared [outcome] of 3 floors and scrapped [Brass kills] clankers."

To decide what number is the result of the Brass Halls game: (- BrassGame() -).
To decide what number is the Brass kills: (- br_allkills -).

Include (-

Constant BR_FP = 1024;
Constant BR_MW = 24;
Constant BR_NCELL = 576;
Constant BR_MAXW = 160;
Constant BR_MAXH = 100;
Constant BR_MAXOBJ = 48;

Constant BRT_CLANKER = 1;
Constant BRT_OIL = 2;
Constant BRT_RIVETS = 3;
Constant BRT_LAMP = 4;

Constant BRS_IDLE = 0;
Constant BRS_CHASE = 1;
Constant BRS_AIM = 2;
Constant BRS_PAIN = 3;
Constant BRS_DEAD = 4;

Constant BRSP_WALK1 = 0;
Constant BRSP_WALK2 = 1;
Constant BRSP_AIM = 2;
Constant BRSP_PAIN = 3;
Constant BRSP_DEAD = 4;
Constant BRSP_OIL = 5;
Constant BRSP_RIVETS = 6;
Constant BRSP_LAMP = 7;

Constant BR_DOOR = 6;
Constant BR_EXIT = 7;

Array br_map -> 576;
Array br_dopen --> 576;
Array br_dmove --> 576;
Array br_dtimer --> 576;
! 7 textures x 6 shades (3 distance bands x lit/side) x 16x16.
Array br_tex --> 10752;
! 8 sprites x 3 distance bands x 16x16; -1 is transparent.
Array br_spr --> 6144;
! The rivet gun, 24x20, without and with muzzle flash.
Array br_gun --> 960;
Array br_cos --> 1024;
Array br_sin --> 1024;
Array br_zbuf --> 160;
Array br_rowcol --> 100;
Array br_fb --> 16000;
Array br_prev --> 16000;
Array br_dminx --> 100;
Array br_dmaxx --> 100;
Array br_ox --> 48;
Array br_oy --> 48;
Array br_otype --> 48;
Array br_ostate --> 48;
Array br_ohp --> 48;
Array br_otimer --> 48;
Array br_ocool --> 48;
Array br_osee --> 48;
Array br_oon --> 48;
Array br_vis --> 48;
Array br_vdist --> 48;
Array br_vx --> 48;
Array br_rowbuf -> 32;
Array br_res --> 2;
! Path distance (in cells) from the player, for the clankers; -1 is unreachable.
Array br_flow --> 576;
Array br_q --> 576;

Global br_win = 0;
Global br_cols = 0;
Global br_rows = 0;
Global br_s = 1;
Global br_offx = 0;
Global br_offy = 0;
Global br_W = 0;
Global br_H = 0;
Global br_tiny = 0;
Global br_pk = 0;
Global br_gs = 1;
Global br_px = 0;
Global br_py = 0;
Global br_pa = 0;
Global br_dirx = 0;
Global br_diry = 0;
Global br_plx = 0;
Global br_ply = 0;
Global br_health = 100;
Global br_ammo = 20;
Global br_floor = 1;
Global br_kills = 0;
Global br_allkills = 0;
Global br_total = 0;
Global br_nobj = 0;
Global br_state = 0;
Global br_stimer = 0;
Global br_flash = 0;
Global br_gunflash = 0;
Global br_guncool = 0;
Global br_kfwd = 0;
Global br_kback = 0;
Global br_kturnl = 0;
Global br_kturnr = 0;
Global br_kstrl = 0;
Global br_kstrr = 0;
Global br_tick = 0;
Global br_capdirty = 0;
Global br_msg = 0;
Global br_msgt = 0;
Global br_startang = 0;
Global br_starthp = 100;
Global br_startammo = 20;
Global br_cleared = 0;
Global br_paused = 0;
Global br_ready = 0;

-).

Include (-

! ---- Small helpers ----

[ BrAbs n;
	if (n < 0) return 0 - n;
	return n;
];

[ BrDist dx dy  a b;
	a = BrAbs(dx);
	b = BrAbs(dy);
	if (a > b) return a + (b * 3) / 8;
	return b + (a * 3) / 8;
];

[ BrShade c pct  r g b;
	r = (((c / 65536) & 255) * pct) / 100;
	g = (((c / 256) & 255) * pct) / 100;
	b = ((c & 255) * pct) / 100;
	return r * 65536 + g * 256 + b;
];

[ BrVary c d  r g b;
	r = ((c / 65536) & 255) + d;
	g = ((c / 256) & 255) + d;
	b = (c & 255) + d;
	if (r < 0) r = 0;
	if (r > 255) r = 255;
	if (g < 0) g = 0;
	if (g > 255) g = 255;
	if (b < 0) b = 0;
	if (b > 255) b = 255;
	return r * 65536 + g * 256 + b;
];

! A cheap repeatable hash, 0..15, for texture grain.
[ BrHash x y s  h;
	h = x * 7 + y * 13 + s * 5 + 3;
	h = h * h * 31 + h * 17 + x * y;
	return (h / 16) & 15;
];

[ BrInitTrig  i f a t c one n twopi;
	@numtof 1 one;
	@atan one t;
	@numtof 8 n;
	@fmul t n twopi;
	@numtof 1024 n;
	for (i = 0: i < 1024: i++) {
		@numtof i f;
		@fdiv f n f;
		@fmul f twopi a;
		@cos a t;
		@fmul t n t;
		@ftonumn t c;
		br_cos-->i = c;
		@sin a t;
		@fmul t n t;
		@ftonumn t c;
		br_sin-->i = c;
	}
];

-).

Include (-

! ---- Textures ----

[ BrTexPut t x y c;
	br_tex-->(t * 1536 + y * 16 + x) = c;
];

! Fill in the five darker variants of texture t from its lit variant.
[ BrTexShades t  v i base c pct;
	base = t * 1536;
	for (v = 1: v < 6: v++) {
		switch (v) {
			1: pct = 76;
			2: pct = 66;
			3: pct = 50;
			4: pct = 42;
			5: pct = 32;
		}
		for (i = 0: i < 256: i++) {
			c = br_tex-->(base + i);
			br_tex-->(base + v * 256 + i) = BrShade(c, pct);
		}
	}
];

[ BrMakeTextures  x y c dx dy row off;
	! 0: brass panels with seams and rivets.
	for (y = 0: y < 16: y++) for (x = 0: x < 16: x++) {
		c = $B08D3C;
		if (y % 8 == 0 || x == 0) c = $6E5520;
		else if (y % 8 == 1 || x == 1) c = $D2B060;
		if ((x == 3 || x == 12) && y % 8 == 4) c = $F0D890;
		if ((x == 3 || x == 12) && y % 8 == 5) c = $7A5E22;
		BrTexPut(0, x, y, BrVary(c, BrHash(x, y, 1) - 8));
	}
	! 1: riveted iron plate.
	for (y = 0: y < 16: y++) for (x = 0: x < 16: x++) {
		c = $6E7178;
		if (x == 0 || y == 0) c = $3E4046;
		else if (x == 15 || y == 15) c = $9094A0;
		else if ((y == 2 || y == 13) && x % 4 == 2) c = $B0B4BC;
		else if ((x == 2 || x == 13) && y % 4 == 2) c = $B0B4BC;
		BrTexPut(1, x, y, BrVary(c, BrHash(x, y, 2) - 8));
	}
	! 2: green pipes on a dark wall.
	for (y = 0: y < 16: y++) for (x = 0: x < 16: x++) {
		c = $26302C;
		off = -1;
		if (x >= 2 && x <= 5) off = x - 2;
		if (x >= 9 && x <= 12) off = x - 9;
		if (off >= 0) {
			switch (off) {
				0: c = $2A6A5A;
				1: c = $3E8C78;
				2: c = $7FD0B8;
				3: c = $356F60;
			}
			if (y == 3 || y == 11) c = $B87333;
		}
		BrTexPut(2, x, y, BrVary(c, BrHash(x, y, 3) - 8));
	}
	! 3: blue-grey stone blocks.
	for (y = 0: y < 16: y++) for (x = 0: x < 16: x++) {
		row = y / 4;
		off = (row & 1) * 4;
		if (y % 4 == 3 || (x + off) % 8 == 7) c = $34363E;
		else c = BrVary($5E6472, (BrHash((x + off) / 8, row, 4) - 8) * 2);
		BrTexPut(3, x, y, BrVary(c, BrHash(x, y, 5) / 2 - 4));
	}
	! 4: a dark brass grille.
	for (y = 0: y < 16: y++) for (x = 0: x < 16: x++) {
		c = $3A2E18;
		if ((x % 4 == 1 || x % 4 == 2) && (y % 4 == 1 || y % 4 == 2)) c = $120E08;
		if (x == 0 || y == 0) c = $8A6E1A;
		BrTexPut(4, x, y, c);
	}
	! 5: a sliding steel door with a brass boss.
	for (y = 0: y < 16: y++) for (x = 0: x < 16: x++) {
		c = $8C949C;
		if (x == 7) c = $4A5056;
		if (x == 8) c = $B4BCC4;
		if (y == 2 || y == 3 || y == 12 || y == 13) c = $5A6066;
		dx = 2 * x - 15;
		dy = 2 * y - 15;
		if (dx * dx + dy * dy < 100) c = $C9A227;
		if (dx * dx + dy * dy < 30) c = $6E5520;
		BrTexPut(5, x, y, BrVary(c, BrHash(x, y, 6) / 2 - 4));
	}
	! 6: the lift panel, a glowing arrow pointing up.
	for (y = 0: y < 16: y++) for (x = 0: x < 16: x++) {
		c = $1E3A2A;
		if (y >= 3 && y <= 7) {
			dx = 2 * x - 15;
			if (BrAbs(dx) <= 2 * (y - 3) + 1) c = $6CFF9C;
		}
		if (y >= 8 && y <= 12 && x >= 6 && x <= 9) c = $6CFF9C;
		if (x <= 1 || x >= 14 || y <= 1 || y >= 14) c = $8A6E1A;
		BrTexPut(6, x, y, c);
	}
	for (x = 0: x < 7: x++) BrTexShades(x);
];

-).

Include (-

! ---- Sprites ----

[ BrSRect sp x0 y0 x1 y1 c  x y;
	for (y = y0: y <= y1: y++)
		for (x = x0: x <= x1: x++)
			br_spr-->(sp * 768 + y * 16 + x) = c;
];

[ BrSClear sp  i;
	for (i = 0: i < 256: i++) br_spr-->(sp * 768 + i) = -1;
];

[ BrSCopy from to  i;
	for (i = 0: i < 256: i++) br_spr-->(to * 768 + i) = br_spr-->(from * 768 + i);
];

[ BrSShades sp  i c;
	for (i = 0: i < 256: i++) {
		c = br_spr-->(sp * 768 + i);
		if (c == -1) {
			br_spr-->(sp * 768 + 256 + i) = -1;
			br_spr-->(sp * 768 + 512 + i) = -1;
		}
		else {
			br_spr-->(sp * 768 + 256 + i) = BrShade(c, 70);
			br_spr-->(sp * 768 + 512 + i) = BrShade(c, 45);
		}
	}
];

! A clanker: a boxy rusted automaton with one red eye.
[ BrClanker sp  ;
	BrSClear(sp);
	BrSRect(sp, 4, 12, 5, 14, $3A3A40);
	BrSRect(sp, 10, 12, 11, 14, $3A3A40);
	BrSRect(sp, 3, 15, 6, 15, $2A2A30);
	BrSRect(sp, 9, 15, 12, 15, $2A2A30);
	BrSRect(sp, 3, 5, 12, 11, $8C5A3C);
	BrSRect(sp, 3, 5, 12, 5, $B07850);
	BrSRect(sp, 5, 8, 10, 8, $402820);
	BrSRect(sp, 5, 10, 10, 10, $402820);
	BrSRect(sp, 4, 6, 4, 6, $D0A060);
	BrSRect(sp, 11, 6, 11, 6, $D0A060);
	BrSRect(sp, 4, 10, 4, 10, $D0A060);
	BrSRect(sp, 11, 10, 11, 10, $D0A060);
	BrSRect(sp, 5, 1, 10, 4, $7A7A80);
	BrSRect(sp, 5, 1, 10, 1, $9A9AA0);
	BrSRect(sp, 7, 2, 8, 3, $FF2020);
	BrSRect(sp, 7, 0, 8, 0, $C0C0C0);
	BrSRect(sp, 1, 6, 2, 10, $6A6A70);
	BrSRect(sp, 13, 6, 14, 10, $6A6A70);
];

[ BrMakeSprites sp;
	BrClanker(BRSP_WALK1);

	BrClanker(BRSP_WALK2);
	BrSRect(BRSP_WALK2, 3, 12, 6, 15, -1);
	BrSRect(BRSP_WALK2, 4, 11, 5, 13, $3A3A40);
	BrSRect(BRSP_WALK2, 3, 14, 6, 14, $2A2A30);

	BrClanker(BRSP_AIM);
	BrSRect(BRSP_AIM, 13, 6, 14, 10, -1);
	BrSRect(BRSP_AIM, 12, 6, 15, 7, $6A6A70);
	BrSRect(BRSP_AIM, 15, 4, 15, 9, $FFE060);
	BrSRect(BRSP_AIM, 7, 2, 8, 3, $FFD040);

	BrClanker(BRSP_PAIN);
	BrSRect(BRSP_PAIN, 3, 5, 12, 11, $D8A880);
	BrSRect(BRSP_PAIN, 7, 2, 8, 3, $FFFFFF);

	BrSClear(BRSP_DEAD);
	BrSRect(BRSP_DEAD, 2, 12, 13, 15, $5A4030);
	BrSRect(BRSP_DEAD, 3, 12, 12, 12, $8C5A3C);
	BrSRect(BRSP_DEAD, 4, 10, 8, 12, $7A7A80);
	BrSRect(BRSP_DEAD, 6, 11, 6, 11, $401010);
	BrSRect(BRSP_DEAD, 10, 11, 10, 11, $D0A060);
	BrSRect(BRSP_DEAD, 12, 13, 12, 13, $D0A060);
	BrSRect(BRSP_DEAD, 1, 14, 1, 14, $6A6A70);

	BrSClear(BRSP_OIL);
	BrSRect(BRSP_OIL, 5, 9, 10, 15, $3E8A3E);
	BrSRect(BRSP_OIL, 6, 8, 9, 8, $2E6A2E);
	BrSRect(BRSP_OIL, 11, 9, 13, 9, $9AA0A8);
	BrSRect(BRSP_OIL, 13, 8, 13, 8, $9AA0A8);
	BrSRect(BRSP_OIL, 5, 12, 10, 12, $E8C040);
	BrSRect(BRSP_OIL, 6, 7, 9, 7, $2E6A2E);

	BrSClear(BRSP_RIVETS);
	BrSRect(BRSP_RIVETS, 4, 11, 11, 15, $8A2A2A);
	BrSRect(BRSP_RIVETS, 4, 11, 11, 11, $B03A3A);
	BrSRect(BRSP_RIVETS, 6, 13, 9, 13, $E8C040);
	BrSRect(BRSP_RIVETS, 5, 10, 5, 10, $C0C4CC);
	BrSRect(BRSP_RIVETS, 7, 10, 7, 10, $C0C4CC);
	BrSRect(BRSP_RIVETS, 9, 10, 9, 10, $C0C4CC);

	BrSClear(BRSP_LAMP);
	BrSRect(BRSP_LAMP, 7, 5, 8, 15, $8A6E1A);
	BrSRect(BRSP_LAMP, 5, 15, 10, 15, $6E5520);
	BrSRect(BRSP_LAMP, 5, 1, 10, 4, $FFE6A0);
	BrSRect(BRSP_LAMP, 6, 0, 9, 0, $8A6E1A);

	for (sp = 0: sp < 8: sp++) BrSShades(sp);
];

[ BrGRect v x0 y0 x1 y1 c  x y;
	for (y = y0: y <= y1: y++)
		for (x = x0: x <= x1: x++)
			br_gun-->(v * 480 + y * 24 + x) = c;
];

! The rivet gun, seen from behind: a brass body, a steel barrel with
! copper coils, and (variant 1) a muzzle flash.
[ BrMakeGun v  i;
	for (v = 0: v < 2: v++) {
		for (i = 0: i < 480: i++) br_gun-->(v * 480 + i) = -1;
		BrGRect(v, 10, 6, 13, 15, $5A5E66);
		BrGRect(v, 11, 6, 11, 15, $8A909A);
		BrGRect(v, 9, 6, 14, 7, $3A3E44);
		BrGRect(v, 9, 9, 14, 9, $B87333);
		BrGRect(v, 9, 12, 14, 12, $B87333);
		BrGRect(v, 6, 15, 17, 19, $C9A227);
		BrGRect(v, 6, 15, 17, 15, $E0C050);
		BrGRect(v, 6, 16, 6, 19, $8A6E1A);
		BrGRect(v, 17, 16, 17, 19, $8A6E1A);
	}
	BrGRect(1, 8, 2, 15, 4, $FFB020);
	BrGRect(1, 10, 0, 13, 5, $FFF0A0);
];

-).

Include (-

! ---- Floors ----

! Decode one map row. The row is an ordinary string, printed into a Glk
! memory stream to get at its characters.
[ BrRow y s  str cur n i;
	cur = glk_stream_get_current();
	str = glk_stream_open_memory(br_rowbuf, 32, 1, 0);
	glk_stream_set_current(str);
	print (string) s;
	glk_stream_set_current(cur);
	glk_stream_close(str, br_res);
	n = br_res-->1;
	if (n > BR_MW) n = BR_MW;
	for (i = 0: i < n: i++) BrCell(i, y, br_rowbuf->i);
];

[ BrAddObj x y t;
	if (br_nobj >= BR_MAXOBJ) return;
	br_ox-->br_nobj = x * BR_FP + 512;
	br_oy-->br_nobj = y * BR_FP + 512;
	br_otype-->br_nobj = t;
	br_ostate-->br_nobj = BRS_IDLE;
	br_ohp-->br_nobj = 35;
	br_otimer-->br_nobj = 0;
	br_ocool-->br_nobj = 20 + random(40);
	br_osee-->br_nobj = 0;
	br_oon-->br_nobj = 1;
	if (t == BRT_CLANKER) br_total++;
	br_nobj++;
];

[ BrCell x y ch  k;
	k = y * BR_MW + x;
	br_map->k = 0;
	switch (ch) {
		'#': br_map->k = 1;
		'%': br_map->k = 2;
		'|': br_map->k = 3;
		'=': br_map->k = 4;
		'+': br_map->k = 5;
		'D': br_map->k = BR_DOOR;
		'X': br_map->k = BR_EXIT;
		'P': br_px = x * BR_FP + 512; br_py = y * BR_FP + 512;
		'C': BrAddObj(x, y, BRT_CLANKER);
		'H': BrAddObj(x, y, BRT_OIL);
		'A': BrAddObj(x, y, BRT_RIVETS);
		'L': BrAddObj(x, y, BRT_LAMP);
	}
];

[ BrFloorName n;
	switch (n) {
		1: print "The Boiler Gallery";
		2: print "The Pump Rooms";
		3: print "The Governor's Vault";
	}
];

@@MAPS@@
[ BrLoadFloor n  i;
	for (i = 0: i < BR_NCELL: i++) {
		br_map->i = 0;
		br_dopen-->i = 0;
		br_dmove-->i = 0;
		br_dtimer-->i = 0;
	}
	br_nobj = 0;
	br_total = 0;
	br_kills = 0;
	switch (n) {
		1: BrFloor1();
		2: BrFloor2();
		3: BrFloor3();
	}
	br_pa = br_startang;
	br_starthp = br_health;
	br_startammo = br_ammo;
	br_state = 0;
	br_msg = 1;
	br_msgt = 60;
	br_kfwd = 0; br_kback = 0; br_kturnl = 0; br_kturnr = 0;
	br_kstrl = 0; br_kstrr = 0;
	br_flash = 0;
	BrSetCamera();
	BrFlow();
	br_capdirty = 1;
];

-).

Include (-

! ---- World rules ----

[ BrFreeAt x y  mx my k c;
	if (x < 0 || y < 0) rfalse;
	mx = x / BR_FP;
	my = y / BR_FP;
	if (mx >= BR_MW || my >= BR_MW) rfalse;
	k = my * BR_MW + mx;
	c = br_map->k;
	if (c == 0) rtrue;
	if (c == BR_DOOR && br_dopen-->k >= BR_FP) rtrue;
	rfalse;
];

[ BrCellAt x y;
	if (x < 0 || y < 0) return -1;
	x = x / BR_FP;
	y = y / BR_FP;
	if (x >= BR_MW || y >= BR_MW) return -1;
	return y * BR_MW + x;
];

[ BrOpenDoor k;
	if (k < 0 || br_map->k ~= BR_DOOR) return;
	if (br_dopen-->k >= BR_FP) br_dtimer-->k = 70;
	else br_dmove-->k = 1;
];

[ BrOccupied k  i;
	if (BrCellAt(br_px, br_py) == k) rtrue;
	for (i = 0: i < br_nobj: i++) {
		if (br_otype-->i == BRT_CLANKER && br_ostate-->i ~= BRS_DEAD
			&& BrCellAt(br_ox-->i, br_oy-->i) == k) rtrue;
	}
	rfalse;
];

[ BrDoors  k;
	for (k = 0: k < BR_NCELL: k++) {
		if (br_map->k ~= BR_DOOR) continue;
		if (br_dmove-->k == 1) {
			br_dopen-->k = br_dopen-->k + 102;
			if (br_dopen-->k >= BR_FP) {
				br_dopen-->k = BR_FP;
				br_dmove-->k = 0;
				br_dtimer-->k = 70;
			}
		}
		else if (br_dmove-->k == -1) {
			if (BrOccupied(k)) br_dmove-->k = 1;
			else {
				br_dopen-->k = br_dopen-->k - 102;
				if (br_dopen-->k <= 0) {
					br_dopen-->k = 0;
					br_dmove-->k = 0;
				}
			}
		}
		else if (br_dopen-->k >= BR_FP) {
			br_dtimer-->k = br_dtimer-->k - 1;
			if (br_dtimer-->k <= 0) {
				if (BrOccupied(k)) br_dtimer-->k = 10;
				else br_dmove-->k = -1;
			}
		}
	}
];

[ BrLOS x0 y0 x1 y1  n i dx dy;
	dx = x1 - x0;
	dy = y1 - y0;
	n = (BrAbs(dx) + BrAbs(dy)) / 256 + 1;
	for (i = 1: i < n: i++)
		if (~~BrFreeAt(x0 + (dx * i) / n, y0 + (dy * i) / n)) rfalse;
	rtrue;
];

[ BrSetCamera;
	br_dirx = br_cos-->br_pa;
	br_diry = br_sin-->br_pa;
	br_plx = (0 - br_diry * br_pk) / BR_FP;
	br_ply = (br_dirx * br_pk) / BR_FP;
];

! Move by (dx, dy), sliding along walls. Walking into a door opens it.
[ BrTryMove dx dy  r e;
	r = 256;
	if (dx > 0) {
		e = br_px + dx + r;
		if (BrFreeAt(e, br_py - r) && BrFreeAt(e, br_py + r)) br_px = br_px + dx;
		else BrOpenDoor(BrCellAt(e, br_py));
	}
	else if (dx < 0) {
		e = br_px + dx - r;
		if (BrFreeAt(e, br_py - r) && BrFreeAt(e, br_py + r)) br_px = br_px + dx;
		else BrOpenDoor(BrCellAt(e, br_py));
	}
	if (dy > 0) {
		e = br_py + dy + r;
		if (BrFreeAt(br_px - r, e) && BrFreeAt(br_px + r, e)) br_py = br_py + dy;
		else BrOpenDoor(BrCellAt(br_px, e));
	}
	else if (dy < 0) {
		e = br_py + dy - r;
		if (BrFreeAt(br_px - r, e) && BrFreeAt(br_px + r, e)) br_py = br_py + dy;
		else BrOpenDoor(BrCellAt(br_px, e));
	}
];

[ BrMsg n;
	br_msg = n;
	br_msgt = 40;
	br_capdirty = 1;
];

[ BrHurt n;
	if (br_state ~= 0) return;
	br_health = br_health - n;
	br_flash = 4;
	if (br_health <= 0) {
		br_health = 0;
		br_state = 1;
	}
	br_capdirty = 1;
];

[ BrPlayer  i sp;
	if (br_kturnl > 0) { br_pa = (br_pa - 18) & 1023; br_kturnl--; }
	if (br_kturnr > 0) { br_pa = (br_pa + 18) & 1023; br_kturnr--; }
	BrSetCamera();
	sp = 120;
	if (br_kfwd > 0) {
		BrTryMove((br_dirx * sp) / BR_FP, (br_diry * sp) / BR_FP);
		br_kfwd--;
	}
	if (br_kback > 0) {
		BrTryMove((0 - br_dirx * sp) / BR_FP, (0 - br_diry * sp) / BR_FP);
		br_kback--;
	}
	sp = 100;
	if (br_kstrr > 0) {
		BrTryMove((0 - br_diry * sp) / BR_FP, (br_dirx * sp) / BR_FP);
		br_kstrr--;
	}
	if (br_kstrl > 0) {
		BrTryMove((br_diry * sp) / BR_FP, (0 - br_dirx * sp) / BR_FP);
		br_kstrl--;
	}
	for (i = 0: i < br_nobj: i++) {
		if (br_oon-->i == 0) continue;
		if (BrAbs(br_ox-->i - br_px) > 420 || BrAbs(br_oy-->i - br_py) > 420) continue;
		if (br_otype-->i == BRT_OIL && br_health < 100) {
			br_health = br_health + 25;
			if (br_health > 100) br_health = 100;
			br_oon-->i = 0;
			BrMsg(2);
		}
		if (br_otype-->i == BRT_RIVETS && br_ammo < 99) {
			br_ammo = br_ammo + 12;
			if (br_ammo > 99) br_ammo = 99;
			br_oon-->i = 0;
			BrMsg(3);
		}
	}
];

[ BrUse  x y k;
	x = br_px + (br_dirx * 900) / BR_FP;
	y = br_py + (br_diry * 900) / BR_FP;
	k = BrCellAt(x, y);
	if (k < 0) return;
	if (br_map->k == BR_DOOR) BrOpenDoor(k);
	else if (br_map->k == BR_EXIT) {
		br_state = 2;
		br_stimer = 30;
		br_cleared = br_floor;
		br_capdirty = 1;
	}
];

[ BrAlert  i k;
	for (i = 0: i < br_nobj: i++) {
		if (br_otype-->i ~= BRT_CLANKER || br_ostate-->i ~= BRS_IDLE) continue;
		k = br_flow-->BrCellAt(br_ox-->i, br_oy-->i);
		if (k >= 0 && k <= 12) br_ostate-->i = BRS_CHASE;
	}
];

[ BrFire  i best bestd det sdx sdy tx ty sx size;
	if (br_guncool > 0 || br_state ~= 0) return;
	if (br_ammo <= 0) {
		BrMsg(4);
		br_guncool = 6;
		return;
	}
	br_ammo--;
	br_gunflash = 4;
	br_guncool = 6;
	br_capdirty = 1;
	det = (br_plx * br_diry - br_dirx * br_ply) / BR_FP;
	if (det == 0) det = 1;
	best = -1;
	bestd = 1000000;
	for (i = 0: i < br_nobj: i++) {
		if (br_otype-->i ~= BRT_CLANKER || br_ostate-->i == BRS_DEAD) continue;
		sdx = br_ox-->i - br_px;
		sdy = br_oy-->i - br_py;
		tx = (br_diry * sdx - br_dirx * sdy) / det;
		ty = (br_plx * sdy - br_ply * sdx) / det;
		if (ty < 128) continue;
		sx = br_W / 2 + ((br_W / 2) * tx) / ty;
		size = (br_H * BR_FP) / ty;
		if (BrAbs(sx - br_W / 2) <= size / 4 + 1 && ty < br_zbuf-->(br_W / 2) + 256
			&& ty < bestd) {
			best = i;
			bestd = ty;
		}
	}
	if (best >= 0) {
		br_ohp-->best = br_ohp-->best - (12 + random(14));
		if (br_ohp-->best <= 0) {
			br_ostate-->best = BRS_DEAD;
			br_kills++;
			br_allkills++;
		}
		else {
			br_ostate-->best = BRS_PAIN;
			br_otimer-->best = 4;
		}
	}
	BrAlert();
];

! Breadth-first search out from the player's cell through floor and doors.
[ BrFlow  i head tail k f n x y;
	for (i = 0: i < BR_NCELL: i++) br_flow-->i = -1;
	k = BrCellAt(br_px, br_py);
	if (k < 0) return;
	br_flow-->k = 0;
	br_q-->0 = k;
	head = 0;
	tail = 1;
	while (head < tail) {
		k = br_q-->head;
		head++;
		f = br_flow-->k + 1;
		x = k % BR_MW;
		y = k / BR_MW;
		for (i = 0: i < 4: i++) {
			switch (i) {
				0: if (x == 0) continue; n = k - 1;
				1: if (x == BR_MW - 1) continue; n = k + 1;
				2: if (y == 0) continue; n = k - BR_MW;
				3: if (y == BR_MW - 1) continue; n = k + BR_MW;
			}
			if (br_flow-->n ~= -1) continue;
			if (br_map->n ~= 0 && br_map->n ~= BR_DOOR) continue;
			br_flow-->n = f;
			br_q-->tail = n;
			tail++;
		}
	}
];

! Walk one step along the flow field, towards the player.
[ BrEnemyPath i  k f x y n j best;
	k = BrCellAt(br_ox-->i, br_oy-->i);
	if (k < 0) return;
	f = br_flow-->k;
	if (f <= 0) return;
	x = k % BR_MW;
	y = k / BR_MW;
	best = -1;
	for (j = 0: j < 4: j++) {
		switch (j) {
			0: if (x == 0) continue; n = k - 1;
			1: if (x == BR_MW - 1) continue; n = k + 1;
			2: if (y == 0) continue; n = k - BR_MW;
			3: if (y == BR_MW - 1) continue; n = k + BR_MW;
		}
		if (br_flow-->n >= 0 && br_flow-->n < f) { best = n; break; }
	}
	if (best < 0) return;
	if (br_map->best == BR_DOOR && br_dopen-->best < BR_FP) {
		BrOpenDoor(best);
		return;
	}
	BrEnemyStep(i, (best % BR_MW) * BR_FP + 512 - br_ox-->i,
		(best / BR_MW) * BR_FP + 512 - br_oy-->i, 40);
];

[ BrEnemyFree x y  r;
	r = 220;
	return BrFreeAt(x - r, y - r) && BrFreeAt(x + r, y - r)
		&& BrFreeAt(x - r, y + r) && BrFreeAt(x + r, y + r);
];

[ BrEnemyStep i dx dy th  ox oy step mx my;
	ox = br_ox-->i;
	oy = br_oy-->i;
	step = 64;
	mx = 0;
	my = 0;
	if (dx > th) mx = step;
	if (dx < 0 - th) mx = 0 - step;
	if (dy > th) my = step;
	if (dy < 0 - th) my = 0 - step;
	if (mx ~= 0) {
		if (BrEnemyFree(ox + mx, oy)) br_ox-->i = ox + mx;
		else BrOpenDoor(BrCellAt(ox + mx * 6, oy));
	}
	if (my ~= 0) {
		if (BrEnemyFree(br_ox-->i, oy + my)) br_oy-->i = oy + my;
		else BrOpenDoor(BrCellAt(br_ox-->i, oy + my * 6));
	}
];

[ BrEnemies  i dx dy d st;
	for (i = 0: i < br_nobj: i++) {
		if (br_otype-->i ~= BRT_CLANKER) continue;
		st = br_ostate-->i;
		if (st == BRS_DEAD) continue;
		if (br_ocool-->i > 0) br_ocool-->i = br_ocool-->i - 1;
		dx = br_px - br_ox-->i;
		dy = br_py - br_oy-->i;
		d = BrDist(dx, dy);
		if ((br_tick + i) % 3 == 0) {
			br_osee-->i = (d < 14 * BR_FP && BrLOS(br_ox-->i, br_oy-->i, br_px, br_py));
		}
		switch (st) {
			BRS_IDLE:
				if (br_osee-->i) br_ostate-->i = BRS_CHASE;
			BRS_CHASE:
				if (br_state ~= 0) continue;
				if (br_osee-->i && br_ocool-->i == 0 && d < 9 * BR_FP && random(100) <= 12) {
					br_ostate-->i = BRS_AIM;
					br_otimer-->i = 6;
				}
				else if (br_osee-->i) {
					if (d > 900) BrEnemyStep(i, dx, dy, 128);
				}
				else BrEnemyPath(i);
			BRS_AIM:
				br_otimer-->i = br_otimer-->i - 1;
				if (br_otimer-->i <= 0) {
					if (br_osee-->i && random(100) <= 80 - (d * 4) / BR_FP) {
						if (d < 3 * BR_FP) BrHurt(6 + random(8));
						else BrHurt(3 + random(5));
					}
					br_ostate-->i = BRS_CHASE;
					br_ocool-->i = 24 + random(24);
				}
			BRS_PAIN:
				br_otimer-->i = br_otimer-->i - 1;
				if (br_otimer-->i <= 0) br_ostate-->i = BRS_CHASE;
		}
	}
];

[ BrTick;
	br_tick++;
	if (br_msgt > 0) {
		br_msgt--;
		if (br_msgt == 0) br_capdirty = 1;
	}
	if (br_flash > 0) br_flash--;
	if (br_gunflash > 0) br_gunflash--;
	if (br_guncool > 0) br_guncool--;
	BrDoors();
	if (br_state == 0) {
		BrPlayer();
		if (br_tick % 8 == 0) BrFlow();
		BrEnemies();
	}
	else if (br_state == 1) {
		BrEnemies();
	}
	else if (br_state == 2) {
		br_stimer--;
		if (br_stimer <= 0) {
			if (br_floor >= 3) {
				br_state = 3;
				br_capdirty = 1;
			}
			else {
				br_floor++;
				BrLoadFloor(br_floor);
			}
		}
	}
];

[ BrKeyTimer t;
	if (t > 0) return 3;
	return 7;
];

[ BrKey key;
	if (br_state == 1) {
		if (key == 'r' or 'R') {
			br_health = 100;
			if (br_startammo < 12) br_ammo = 12;
			else br_ammo = br_startammo;
			br_allkills = br_allkills - br_kills;
			BrLoadFloor(br_floor);
		}
		return;
	}
	if (br_state ~= 0) return;
	if (key == 'p' or 'P') {
		br_paused = ~~br_paused;
		br_capdirty = 1;
		return;
	}
	if (br_paused) return;
	if (key == -4 or 'w' or 'W') { br_kfwd = BrKeyTimer(br_kfwd); br_kback = 0; }
	else if (key == -5 or 's' or 'S') { br_kback = BrKeyTimer(br_kback); br_kfwd = 0; }
	else if (key == -2) { br_kturnl = BrKeyTimer(br_kturnl); br_kturnr = 0; }
	else if (key == -3) { br_kturnr = BrKeyTimer(br_kturnr); br_kturnl = 0; }
	else if (key == 'a' or 'A' or ',') { br_kstrl = BrKeyTimer(br_kstrl); br_kstrr = 0; }
	else if (key == 'd' or 'D' or '.') { br_kstrr = BrKeyTimer(br_kstrr); br_kstrl = 0; }
	else if (key == ' ') BrFire();
	else if (key == 'e' or 'E' or -6) BrUse();
];

-).

Include (-

! ---- Rendering ----

[ BrSetupView  i n a b c t;
	glk_window_get_size(br_win, boing_sz, boing_sz + 4);
	br_cols = boing_sz-->0;
	br_rows = boing_sz-->1;
	if (br_cols > BOING_MAXW) br_cols = BOING_MAXW;
	if (br_rows > BOING_MAXROWS) br_rows = BOING_MAXROWS;
	br_s = 1;
	while (br_cols / br_s > BR_MAXW || (br_rows * 2) / br_s > BR_MAXH) br_s++;
	br_W = br_cols / br_s;
	br_H = ((br_rows * 2) / br_s) & (~1);
	br_tiny = (br_W < 48 || br_H < 30);
	if (br_tiny) return;
	br_offx = (br_cols - br_W * br_s) / 2;
	br_offy = (br_rows * 2 - br_H * br_s) / 2;
	br_pk = (br_W * BR_FP) / (2 * br_H);
	if (br_pk < 600) br_pk = 600;
	if (br_pk > 1100) br_pk = 1100;
	br_gs = br_H / 36;
	if (br_gs < 1) br_gs = 1;
	! Ceiling darkens upward, floor lightens downward.
	for (i = 0: i < br_H: i++) {
		if (i < br_H / 2) {
			t = (i * 100) / (br_H / 2);
			a = 20 + (38 * t) / 100;
			b = 16 + (32 * t) / 100;
			c = 12 + (26 * t) / 100;
		}
		else {
			t = ((i - br_H / 2) * 100) / (br_H / 2);
			a = 46 + (60 * t) / 100;
			b = 38 + (52 * t) / 100;
			c = 30 + (40 * t) / 100;
		}
		br_rowcol-->i = a * 65536 + b * 256 + c;
	}
	n = br_cols * br_rows;
	for (i = 0: i < n: i++) {
		boing_top-->i = -1;
		boing_bot-->i = -1;
	}
	n = br_W * br_H;
	for (i = 0: i < n: i++) br_prev-->i = -1;
	boing_curfg = -1;
	boing_curbg = -1;
	BrSetCamera();
];

[ BrWalls  x W H camx rdx rdy mx my ddx ddy stx sty sdx sdy side n wt k hit
	perp wx frac tx tnum lh ys ye step tpos tb idx y o band;
	W = br_W;
	H = br_H;
	for (x = 0: x < W: x++) {
		camx = (2 * x * BR_FP) / W - BR_FP;
		rdx = br_dirx + (br_plx * camx) / BR_FP;
		rdy = br_diry + (br_ply * camx) / BR_FP;
		mx = br_px / BR_FP;
		my = br_py / BR_FP;
		if (rdx == 0) ddx = 1048576;
		else {
			ddx = (BR_FP * BR_FP) / BrAbs(rdx);
			if (ddx > 1048576) ddx = 1048576;
		}
		if (rdy == 0) ddy = 1048576;
		else {
			ddy = (BR_FP * BR_FP) / BrAbs(rdy);
			if (ddy > 1048576) ddy = 1048576;
		}
		if (rdx < 0) { stx = -1; sdx = ((br_px - mx * BR_FP) * ddx) / BR_FP; }
		else { stx = 1; sdx = (((mx + 1) * BR_FP - br_px) * ddx) / BR_FP; }
		if (rdy < 0) { sty = -1; sdy = ((br_py - my * BR_FP) * ddy) / BR_FP; }
		else { sty = 1; sdy = (((my + 1) * BR_FP - br_py) * ddy) / BR_FP; }
		hit = 0;
		o = 0;
		wt = 1;
		for (n = 0: n < 64 && hit == 0: n++) {
			if (sdx < sdy) { sdx = sdx + ddx; mx = mx + stx; side = 0; }
			else { sdy = sdy + ddy; my = my + sty; side = 1; }
			if (mx < 0 || my < 0 || mx >= BR_MW || my >= BR_MW) { hit = 1; wt = 1; break; }
			k = my * BR_MW + mx;
			wt = br_map->k;
			if (wt == 0) continue;
			if (wt == BR_DOOR) {
				! A sliding door: the panel covers [open, 1) of the cell.
				if (side == 0) perp = sdx - ddx; else perp = sdy - ddy;
				if (side == 0) wx = br_py + (perp * rdy) / BR_FP;
				else wx = br_px + (perp * rdx) / BR_FP;
				frac = wx & (BR_FP - 1);
				o = br_dopen-->k;
				if (frac >= o) hit = 1;
				continue;
			}
			hit = 1;
		}
		if (side == 0) perp = sdx - ddx; else perp = sdy - ddy;
		if (perp < 8) perp = 8;
		br_zbuf-->x = perp;
		if (side == 0) wx = br_py + (perp * rdy) / BR_FP;
		else wx = br_px + (perp * rdx) / BR_FP;
		frac = wx & (BR_FP - 1);
		if (wt == BR_DOOR) {
			tx = ((frac - o) * 16) / BR_FP;
			tnum = 5;
		}
		else {
			tx = (frac * 16) / BR_FP;
			if (side == 0 && rdx > 0) tx = 15 - tx;
			if (side == 1 && rdy < 0) tx = 15 - tx;
			if (wt == BR_EXIT) tnum = 6;
			else tnum = wt - 1;
		}
		if (tx < 0) tx = 0;
		if (tx > 15) tx = 15;
		if (perp < 3 * BR_FP) band = 0;
		else if (perp < 7 * BR_FP) band = 1;
		else band = 2;
		tb = tnum * 1536 + (band * 2 + side) * 256 + tx;
		lh = (H * BR_FP) / perp;
		if (lh < 1) lh = 1;
		ys = H / 2 - lh / 2;
		ye = ys + lh;
		step = (16 * 65536) / lh;
		tpos = 0;
		if (ys < 0) { tpos = (0 - ys) * step; ys = 0; }
		if (ye > H) ye = H;
		idx = ys * W + x;
		for (y = ys: y < ye: y++) {
			br_fb-->idx = br_tex-->(tb + ((tpos / 65536) & 15) * 16);
			tpos = tpos + step;
			idx = idx + W;
		}
	}
];

[ BrSprites  i j n t det sdx sdy tx ty sx size x0 y0 x1 y1 cx cy u v sp base c band W H;
	W = br_W;
	H = br_H;
	det = (br_plx * br_diry - br_dirx * br_ply) / BR_FP;
	if (det == 0) det = 1;
	n = 0;
	for (i = 0: i < br_nobj: i++) {
		if (br_oon-->i == 0) continue;
		sdx = br_ox-->i - br_px;
		sdy = br_oy-->i - br_py;
		ty = (br_plx * sdy - br_ply * sdx) / det;
		if (ty < 96) continue;
		tx = (br_diry * sdx - br_dirx * sdy) / det;
		br_vis-->n = i;
		br_vdist-->n = ty;
		br_vx-->n = tx;
		n++;
	}
	! Insertion sort, farthest first.
	for (i = 1: i < n: i++) {
		j = i;
		while (j > 0 && br_vdist-->(j - 1) < br_vdist-->j) {
			t = br_vdist-->j; br_vdist-->j = br_vdist-->(j - 1); br_vdist-->(j - 1) = t;
			t = br_vis-->j; br_vis-->j = br_vis-->(j - 1); br_vis-->(j - 1) = t;
			t = br_vx-->j; br_vx-->j = br_vx-->(j - 1); br_vx-->(j - 1) = t;
			j = j - 1;
		}
	}
	for (j = 0: j < n: j++) {
		i = br_vis-->j;
		ty = br_vdist-->j;
		tx = br_vx-->j;
		switch (br_otype-->i) {
			BRT_OIL: sp = BRSP_OIL;
			BRT_RIVETS: sp = BRSP_RIVETS;
			BRT_LAMP: sp = BRSP_LAMP;
			default:
				switch (br_ostate-->i) {
					BRS_DEAD: sp = BRSP_DEAD;
					BRS_AIM: sp = BRSP_AIM;
					BRS_PAIN: sp = BRSP_PAIN;
					BRS_CHASE: sp = BRSP_WALK1 + ((br_tick / 5 + i) & 1);
					default: sp = BRSP_WALK1;
				}
		}
		if (ty < 3 * BR_FP) band = 0;
		else if (ty < 7 * BR_FP) band = 1;
		else band = 2;
		base = sp * 768 + band * 256;
		sx = W / 2 + ((W / 2) * tx) / ty;
		size = (H * BR_FP) / ty;
		if (size < 1) continue;
		x0 = sx - size / 2;
		y0 = H / 2 - size / 2;
		x1 = x0 + size;
		y1 = y0 + size;
		if (x1 > W) x1 = W;
		if (y1 > H) y1 = H;
		cx = x0;
		if (cx < 0) cx = 0;
		for (: cx < x1: cx++) {
			if (ty >= br_zbuf-->cx) continue;
			u = ((cx - x0) * 16) / size;
			cy = y0;
			if (cy < 0) cy = 0;
			for (: cy < y1: cy++) {
				v = ((cy - y0) * 16) / size;
				c = br_spr-->(base + v * 16 + u);
				if (c ~= -1) br_fb-->(cy * W + cx) = c;
			}
		}
	}
];

[ BrGun  v x y c x0 y0 gx gy W;
	W = br_W;
	if (br_state == 1) return;
	v = 0;
	if (br_gunflash > 0) v = 1;
	x0 = W / 2 - 12 * br_gs;
	y0 = br_H - 20 * br_gs;
	if (br_kfwd > 0 || br_kback > 0) y0 = y0 + ((br_tick / 3) & 1);
	for (gy = 0: gy < 20 * br_gs: gy++) {
		y = y0 + gy;
		if (y < 0 || y >= br_H) continue;
		for (gx = 0: gx < 24 * br_gs: gx++) {
			x = x0 + gx;
			if (x < 0 || x >= W) continue;
			c = br_gun-->(v * 480 + (gy / br_gs) * 24 + gx / br_gs);
			if (c ~= -1) br_fb-->(y * W + x) = c;
		}
	}
];

[ BrCompose  y x base c W H t;
	W = br_W;
	H = br_H;
	if (br_state == 2 || br_state == 3) {
		for (y = 0: y < H: y++) {
			base = y * W;
			c = BrShade(br_rowcol-->y, 30);
			for (x = 0: x < W: x++) br_fb-->(base + x) = c;
		}
		return;
	}
	for (y = 0: y < H: y++) {
		base = y * W;
		c = br_rowcol-->y;
		for (x = 0: x < W: x++) br_fb-->(base + x) = c;
	}
	BrWalls();
	BrSprites();
	BrGun();
	! A red frame when hurt (and while dead).
	if (br_flash > 0 || br_state == 1) {
		t = 2;
		for (y = 0: y < H: y++) {
			for (x = 0: x < W: x++) {
				if (y < t || y >= H - t || x < t || x >= W - t)
					br_fb-->(y * W + x) = $C01010;
			}
		}
	}
	! Crosshair.
	if (br_state == 0) {
		br_fb-->((H / 2) * W + W / 2) = BrVary(br_fb-->((H / 2) * W + W / 2), 90);
	}
];

! Scale the view onto cells and redraw only what changed (as in Invaders).
[ BrDraw full  lx ly k r c py ly0 ly1 x0 x1 top bot idx need a b W H s;
	if (br_tiny) return;
	W = br_W;
	H = br_H;
	s = br_s;
	for (ly = 0: ly < H: ly++) {
		br_dminx-->ly = W;
		br_dmaxx-->ly = -1;
		k = ly * W;
		for (lx = 0: lx < W: lx++) {
			if (br_fb-->k ~= br_prev-->k) {
				br_prev-->k = br_fb-->k;
				if (lx < br_dminx-->ly) br_dminx-->ly = lx;
				br_dmaxx-->ly = lx;
			}
			k++;
		}
	}
	glk_set_window(br_win);
	for (r = 0: r < br_rows: r++) {
		py = 2 * r - br_offy;
		ly0 = -1;
		ly1 = -1;
		if (py >= 0 && py < H * s) ly0 = py / s;
		py++;
		if (py >= 0 && py < H * s) ly1 = py / s;
		if (full) {
			x0 = 0;
			x1 = br_cols - 1;
		}
		else {
			a = W;
			b = -1;
			if (ly0 >= 0) { a = br_dminx-->ly0; b = br_dmaxx-->ly0; }
			if (ly1 >= 0) {
				if (br_dminx-->ly1 < a) a = br_dminx-->ly1;
				if (br_dmaxx-->ly1 > b) b = br_dmaxx-->ly1;
			}
			if (b < 0) continue;
			x0 = br_offx + a * s;
			x1 = br_offx + (b + 1) * s - 1;
		}
		need = 1;
		for (c = x0: c <= x1: c++) {
			lx = c - br_offx;
			if (lx < 0 || lx >= W * s) {
				top = 0;
				bot = 0;
			}
			else {
				lx = lx / s;
				if (ly0 >= 0) top = br_fb-->(ly0 * W + lx); else top = 0;
				if (ly1 >= 0) bot = br_fb-->(ly1 * W + lx); else bot = 0;
			}
			idx = r * br_cols + c;
			if (boing_top-->idx == top && boing_bot-->idx == bot) {
				need = 1;
				continue;
			}
			if (need) {
				glk_window_move_cursor(br_win, c, r);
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

[ BrCaption;
	br_capdirty = 0;
	if (gg_statuswin == 0) return;
	glk_set_window(gg_statuswin);
	glk_window_clear(gg_statuswin);
	glk_window_move_cursor(gg_statuswin, 1, 0);
	print "BRASS HALLS  F", br_floor, "  HP ", br_health, "  Rivets ", br_ammo,
		"  Clankers ", br_kills, "/", br_total, "   ";
	if (br_state == 1) print "SCRAPPED!  R: retry floor  Q: quit";
	else if (br_state == 2) print "Lift going up...";
	else if (br_state == 3) print "The Halls are quiet.  Q: return";
	else if (br_paused) print "PAUSED  P: resume";
	else if (br_msgt > 0) {
		switch (br_msg) {
			1: print "Floor ", br_floor, ": "; BrFloorName(br_floor);
			2: print "Oil can: +25 HP";
			3: print "Rivet box: +12";
			4: print "Out of rivets!";
		}
	}
	else print "Space:fire E:use Q:quit";
	glk_set_window(gg_mainwin);
];

! Returns the number of floors cleared (0 to 3), or -1 without the
! colour extension, -2 without timers, -3 if the window cannot be opened,
! -4 if the screen is too small.
[ BrassGame  done key ev;
	if (glk_gestalt($1100, 0) == 0) return -1;
	if (glk_gestalt(gestalt_Timer, 0) == 0) return -2;

	glk_stylehint_set(wintype_TextGrid, style_Normal, stylehint_ReverseColor, 0);
	br_win = glk_window_open(gg_mainwin, winmethod_Above + winmethod_Proportional,
		100, wintype_TextGrid, 1068);
	glk_stylehint_set(wintype_TextGrid, style_Normal, stylehint_ReverseColor, 1);
	if (br_win == 0) return -3;

	BrSetupView();
	if (br_tiny) {
		glk_window_close(br_win, 0);
		br_win = 0;
		return -4;
	}
	if (~~br_ready) {
		BrInitTrig();
		BrMakeTextures();
		BrMakeSprites();
		BrMakeGun();
		br_ready = 1;
	}
	br_health = 100;
	br_ammo = 20;
	br_floor = 1;
	br_cleared = 0;
	br_allkills = 0;
	br_paused = 0;
	BrLoadFloor(1);
	BrCaption();
	BrCompose();
	BrDraw(1);
	glk_request_char_event(br_win);
	glk_request_timer_events(50);

	while (~~done) {
		glk_select(gg_event);
		ev = gg_event-->0;
		if (ev == evtype_Timer) {
			if (~~(br_paused || br_tiny)) {
				BrTick();
				BrCompose();
				BrDraw(0);
			}
			if (br_capdirty) BrCaption();
		}
		else if (ev == evtype_CharInput) {
			key = gg_event-->2;
			if (key == 'q' or 'Q' or -8) done = 1;
			else {
				BrKey(key);
				if (br_capdirty) BrCaption();
				glk_request_char_event(br_win);
			}
		}
		else if (ev == evtype_Arrange) {
			BrSetupView();
			if (~~br_tiny) {
				BrCompose();
				BrDraw(1);
			}
			BrCaption();
		}
	}

	glk_request_timer_events(0);
	glk_window_close(br_win, 0);
	br_win = 0;
	return br_cleared;
];

-).
