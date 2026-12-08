/* model.c - FIRING TABLE reference model (see model.h). */
#include <stdio.h>
#include <stdlib.h>
#include "model.h"

/* rng8: J. Metcalf's xorshift16 (7,9,8), simulated instruction by
 * instruction exactly as src/game/world.s runs it; returns A (= new hi). */
uint8_t rng8(uint16_t *s)
{
    unsigned lo = *s & 0xFF, hi = *s >> 8, a, c;
    c = hi & 1;                         /* lda hi / lsr */
    a = (c << 7) | (lo >> 1); c = lo & 1;   /* lda lo / ror */
    a ^= hi; hi = a;                    /* eor hi / sta hi */
    { unsigned c2 = a & 1; a = (c << 7) | (a >> 1); c = c2; }  /* ror */
    a ^= lo; lo = a;                    /* eor lo / sta lo */
    a ^= hi; hi = a;                    /* eor hi / sta hi */
    *s = (uint16_t)(lo | hi << 8);
    return (uint8_t)a;
}

uint8_t colof(int xu) { return xu < 160 ? (uint8_t)(xu >> 1) : (uint8_t)(80 + ((xu - 160) >> 2)); }
int col_first_unit(int c) { return c < 80 ? 2 * c : 160 + 4 * (c - 80); }

static const uint8_t MODE_T[4][2] = { {LAND, LAND}, {SEA, SEA}, {LAND, SEA}, {SEA, LAND} };

void gen_round(Round *r, uint16_t seed, uint8_t mode)
{
    int xu, c, v, side;
    int32_t h, s = 0;
    uint8_t F[NCOL];
    r->rng = seed ? seed : 1;
    r->mode = mode & 3;
    r->side_t[0] = MODE_T[r->mode][0];
    r->side_t[1] = MODE_T[r->mode][1];
    h = (40 + (rng8(&r->rng) & 63)) << 8;
    for (xu = 0; xu < WORLD_W; xu++) {
        if ((xu & 7) == 0)
            s = ((int32_t)rng8(&r->rng) - 128) * 2;
        h += s;
        if (h < (HLO << 8)) { h = HLO << 8; s = -s; }
        else if (h > (HHI << 8)) { h = HHI << 8; s = -s; }
        c = colof(xu);
        if (col_first_unit(c) == xu)
            F[c] = (uint8_t)(h >> 8);
    }
    r->island = 0;
    if (r->side_t[0] == SEA && r->side_t[1] == SEA)
        r->island = (rng8(&r->rng) & 3) == 0;
    for (c = 0; c < NCOL; c++) {
        int u = col_first_unit(c), d;
        side = u < 160 ? 0 : 1;
        d = u < 160 ? 160 - u : u - 160;
        if (r->side_t[side] == SEA) {
            r->H[c] = WL; r->ct[c] = CT_WATER;
        } else {
            r->H[c] = F[c]; r->ct[c] = CT_LAND;
            if (r->side_t[1 - side] == SEA && r->H[c] > WL + 4 + d)
                r->H[c] = (uint8_t)(WL + 4 + d);
        }
        if (r->island && d < 24) {
            r->H[c] = (uint8_t)(WL + (24 - d) * 2); r->ct[c] = CT_LAND;
        }
    }
    do v = rng8(&r->rng) & 63; while (v >= 48);
    r->gx[0] = (uint16_t)(24 + 2 * v);
    do v = rng8(&r->rng) & 31; while (v >= 24);
    r->gx[1] = (uint16_t)(200 + 4 * v);
    for (side = 0; side < 2; side++) {
        if (r->side_t[side] == LAND) {
            uint8_t gy = r->H[colof(r->gx[side])] & 0xF8;
            if (gy < HLO) gy = HLO;
            r->gy[side] = gy;
            for (c = colof(r->gx[side] - PLAT); c <= colof(r->gx[side] + PLAT - 1); c++) {
                r->H[c] = gy; r->ct[c] = CT_LAND;
            }
        } else
            r->gy[side] = WL;
    }
    do v = rng8(&r->rng) & 63; while (v >= 41);
    r->wind = (int8_t)(v - 20);
    do v = rng8(&r->rng) & 15; while (v >= 11);
    r->tidx = (uint8_t)v;
    if (r->mode == 0) {
        do v = rng8(&r->rng) & 7; while (v >= 7);
        r->aidx = (uint8_t)v;
    } else
        r->aidx = 0;
}

void gust(Round *r)
{
    int v, w;
    do v = rng8(&r->rng) & 7; while (v >= 5);
    w = r->wind + v - 2;
    if (w > 20) w = 20;
    if (w < -20) w = -20;
    r->wind = (int8_t)w;
}

uint8_t kfor(const Round *r, int side)
{
    int ab = r->aidx + r->gy[side] / 25;
    if (ab > 11) ab = 11;
    return KTAB[r->tidx * 12 + ab];
}

void shell_init_raw(Shell *s, int x0u, int y0px, int dir, int angle, int charge, int wind, uint8_t k)
{
    int32_t sp = charge * SPD;
    s->vy = sp * SIN8[angle];
    s->vx = (sp * SIN8[90 - angle]) >> 1;
    if (dir < 0) s->vx = -s->vx;
    s->x = (int32_t)x0u << 8;
    s->y = (int32_t)y0px << 8;
    s->wv = (int16_t)(wind * WS);
    s->k = k;
    s->maxv = 0;
}

void shell_init(Shell *s, const Round *r, int side, int angle, int charge)
{
    int dir = side == 0 ? 1 : -1;
    if (r->side_t[side] == LAND)
        shell_init_raw(s, r->gx[side] + 4 * dir, r->gy[side] + 8, dir, angle, charge, r->wind, kfor(r, side));
    else
        shell_init_raw(s, r->gx[side] + 6 * dir, WL + 16, dir, angle, charge, r->wind, kfor(r, side));
}

static int bad;
static int32_t drag(int32_t v, uint8_t k)
{
    int32_t m = v < 0 ? -v : v, p = m * k, d = p >> 6;
    if (m > 32767 || p >= (1 << 22)) bad = 1;
    return v < 0 ? -d : d;
}

/* asr8: arithmetic shift of a 24-bit value = take bytes 1-2 (floor) */
static int32_t asr8(int32_t v) { return v >> 8; }

int phys_step(Shell *s)
{
    int32_t rel, dx, dy;
    bad = 0;
    rel = asr8(s->vx) - s->wv;
    if (rel > 32767 || rel < -32768) bad = 1;
    dx = drag(rel, s->k);
    dy = drag(asr8(s->vy), s->k);
    s->vx -= dx;
    s->vy -= G_ACC + dy;
    s->x += asr8(s->vx);
    s->y += asr8(s->vy);
#define CHK24(v) if ((v) >= (1 << 23) || (v) < -(1 << 23)) bad = 1
    CHK24(s->vx); CHK24(s->vy); CHK24(s->x); CHK24(s->y);
    return bad ? -1 : 0;
}

int collide(const Round *r, const Shell *s, int side, int steps)
{
    int e = 1 - side, xi, yi, bx, by, base, blast, c, dx;
    if (s->x < 0) return R_OUTL;
    if (s->x >= (WORLD_W << 8)) return R_OUTR;
    xi = s->x >> 8; yi = s->y >> 8;
    if (r->side_t[e] == LAND) { bx = G_BOXX; by = G_BOXY; base = r->gy[e]; blast = G_BLAST; }
    else { bx = S_BOXX; by = S_BOXY; base = WL; blast = S_BLAST; }
    dx = abs(xi - r->gx[e]);
    if (dx <= bx && yi >= base && yi < base + by) return R_HIT;
    c = colof(xi);
    if (yi < r->H[c]) {
        if (dx <= blast) return R_HIT;
        return r->ct[c] == CT_WATER ? R_WATER : R_GROUND;
    }
    if (steps >= MAXSTEPS) return R_LOST;
    return R_FLYING;
}

int table_row(const Round *r, int side, int angle, int charge, int *range_u, int *apex_px)
{
    Shell s;
    int level = r->side_t[side] == LAND ? r->gy[side] : WL, t, x0, maxy;
    int dir = side == 0 ? 1 : -1;
    shell_init(&s, r, side, angle, charge);
    x0 = s.x >> 8; maxy = s.y >> 8;
    for (t = 1; t <= MAXSTEPS; t++) {
        phys_step(&s);
        if ((s.y >> 8) > maxy) maxy = s.y >> 8;
        if ((s.y >> 8) < level) break;
    }
    *range_u = dir > 0 ? (s.x >> 8) - x0 : x0 - (s.x >> 8);
    *apex_px = maxy - level;
    return t;
}

void cell_of(int xi, int yi, int *wc, int *row, int *qbit)
{
    int qx, qy;
    *wc = colof(xi);
    *row = 24 - (yi >> 3);
    qx = xi < 160 ? (xi & 1) : (((xi - 160) >> 1) & 1);
    qy = (yi & 7) >= 4 ? 0 : 1;
    *qbit = 1 << (qy * 2 + qx);
}
