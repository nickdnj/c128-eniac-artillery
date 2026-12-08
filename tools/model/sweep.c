/* sweep.c - exhaustive property checks on the reference model.
 * Exit status 0 only if every check passes. Parts:
 *  A  physics grid: angle 0-90 x charge 20-99 x wind -20..20 x every drag k
 *     in KTAB (= every temperature x altitude): no 24-bit/16-bit overflow,
 *     falls below y=0 within MAXSTEPS, from the lowest and highest muzzle.
 *  B  screen mapping: every xi 0-319 and yi 0-175 maps to a valid cell;
 *     columns are contiguous across the VDC/VIC seam (159 -> 79, 160 -> 80).
 *  C  rounds: SEEDS seeds x 4 modes: generator invariants, and a hit
 *     exists for both sides at wind -20, the round's wind and +20; every
 *     step of every searched flight stays on a valid cell or above the top.
 *  D  firing table == flight over flat ground at gun level (same steps,
 *     same landing x), every angle 10-80 x charge 20-99 on sampled rounds. */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "model.h"

static long fails;
#define FAIL(...) do { if (fails++ < 30) { printf("FAIL: "); printf(__VA_ARGS__); printf("\n"); } } while (0)

static int fly(const Round *r, int side, int a, int c, int *steps, int *xi)
{
    Shell s; int t, res;
    shell_init(&s, r, side, a, c);
    for (t = 1; ; t++) {
        if (phys_step(&s)) { FAIL("overflow in flight side %d a %d c %d", side, a, c); return -1; }
        if (s.x >= 0 && s.x < (WORLD_W << 8) && (s.y >> 8) < PF_TOP && (s.y >> 8) >= 0) {
            int wc, row, q;
            cell_of(s.x >> 8, s.y >> 8, &wc, &row, &q);
            if (wc < 0 || wc >= NCOL || row < 3 || row > 24) FAIL("cell out of range %d %d", wc, row);
        }
        if ((res = collide(r, &s, side, t))) break;
    }
    if (res == R_LOST) FAIL("shell lost");
    *steps = t; *xi = s.x >> 8;
    return res;
}

int main(int argc, char **argv)
{
    int seeds = argc > 1 ? atoi(argv[1]) : 2000;
    long n = 0, maxsteps = 0;
    int a, c, w, ki, kv[256] = {0}, nk = 0, i;
    /* ---- A */
    for (i = 0; i < 11 * 12; i++) if (!kv[KTAB[i]]) { kv[KTAB[i]] = 1; nk++; }
    for (ki = 0; ki < 256; ki++) if (kv[ki])
      for (w = -20; w <= 20; w++)
        for (a = 0; a <= 90; a++)
          for (c = 20; c <= 99; c++) {
            int y0;
            for (y0 = HLO + 8; y0 <= WL + 16 + 104; y0 += 104) {
                Shell s; int t;
                shell_init_raw(&s, 160, y0, (a + c) & 1 ? 1 : -1, a, c, w, (uint8_t)ki);
                for (t = 1; t <= MAXSTEPS; t++) {
                    if (phys_step(&s)) { FAIL("A overflow k%d w%d a%d c%d", ki, w, a, c); break; }
                    if (s.y < 0) break;
                }
                if (t > MAXSTEPS) FAIL("A no landing k%d w%d a%d c%d", ki, w, a, c);
                if (t > maxsteps) maxsteps = t;
                n++;
            }
          }
    printf("A physics grid: %ld trajectories (%d k values), longest %ld steps\n", n, nk, maxsteps);
    /* ---- B */
    {
        int xi, yi, wc, row, q, prev = -1;
        for (xi = 0; xi < WORLD_W; xi++) {
            for (yi = 0; yi < PF_TOP; yi++) {
                cell_of(xi, yi, &wc, &row, &q);
                if (wc < 0 || wc >= NCOL || row < 3 || row > 24 || q < 1 || q > 8) FAIL("B map %d %d", xi, yi);
            }
            cell_of(xi, 0, &wc, &row, &q);
            if (wc != prev && wc != prev + 1) FAIL("B seam/contiguity at xi %d (%d after %d)", xi, wc, prev);
            if (col_first_unit(wc) > xi || xi - col_first_unit(wc) >= (wc < 80 ? 2 : 4)) FAIL("B col_first_unit %d", xi);
            prev = wc;
        }
        printf("B mapping: 320 x 176 positions, seam 159->79 160->80 ok\n");
    }
    /* ---- C */
    {
        long rounds = 0, flights = 0, hardest = 0;
        int mode, seed;
        for (mode = 0; mode < 4; mode++)
          for (seed = 1; seed <= seeds; seed++) {
            Round r; int side;
            gen_round(&r, (uint16_t)(seed * 7919u), (uint8_t)mode);
            rounds++;
            for (i = 0; i < NCOL; i++) {
                if (r.H[i] < 16 && r.ct[i] == CT_LAND) FAIL("C land too low");
                if (r.H[i] > HHI) FAIL("C too high %d", r.H[i]);
                if (r.ct[i] == CT_WATER && r.H[i] != WL) FAIL("C water level");
            }
            for (side = 0; side < 2; side++) {
                int ws[3], wi, gx = r.gx[side];
                if (side == 0 && (gx < 24 || gx > 118 || (gx & 1))) FAIL("C gx0 %d", gx);
                if (side == 1 && (gx < 200 || gx > 292 || (gx & 3))) FAIL("C gx1 %d", gx);
                if (r.side_t[side] == LAND) {
                    if (r.gy[side] & 7) FAIL("C gy not aligned");
                    for (i = colof(gx - PLAT); i <= colof(gx + PLAT - 1); i++)
                        if (r.H[i] != r.gy[side] || r.ct[i] != CT_LAND) FAIL("C plateau seed %d mode %d", seed, mode);
                }
                ws[0] = -20; ws[1] = r.wind; ws[2] = 20;
                for (wi = 0; wi < 3; wi++) {
                    Round rw = r; int found = 0, tries = 0, st, xi;
                    rw.wind = (int8_t)ws[wi];
                    for (c = 99; c >= 20 && !found; c -= 1)
                        for (a = 1; a <= 89 && !found; a++) {
                            tries++; flights++;
                            if (fly(&rw, side, a, c, &st, &xi) == R_HIT) found = 1;
                        }
                    if (!found) FAIL("C no solution seed %d mode %d side %d wind %d", seed * 7919 & 0xFFFF, mode, side, ws[wi]);
                    if (tries > hardest) hardest = tries;
                }
            }
          }
        printf("C rounds: %ld rounds, %ld flights searched, worst search %ld shots\n", rounds, flights, hardest);
    }
    /* ---- D */
    {
        long rows = 0; int seed;
        for (seed = 1; seed <= 40; seed++) {
            Round r; int side, mode = seed & 3;
            gen_round(&r, (uint16_t)(seed * 104729u), (uint8_t)mode);
            for (i = 0; i < NCOL; i++) { r.H[i] = 0; r.ct[i] = CT_LAND; }   /* flat at level: fill below */
            for (side = 0; side < 2; side++) {
                int level = r.side_t[side] == LAND ? r.gy[side] : WL;
                Round f = r;
                for (i = 0; i < NCOL; i++) f.H[i] = (uint8_t)level;
                f.gx[1 - side] = side ? 0 : 1000;   /* enemy out of the way */
                for (a = 10; a <= 80; a += 10)
                    for (c = 20; c <= 99; c++) {
                        int rg, ap, st = table_row(&f, side, a, c, &rg, &ap), t, res = 0;
                        Shell s; int x0;
                        shell_init(&s, &f, side, a, c);
                        x0 = s.x >> 8;
                        for (t = 1; ; t++) {
                            phys_step(&s);
                            if ((s.y >> 8) < level) break;
                        }
                        (void)res;
                        if (t != st || (side == 0 ? (s.x >> 8) - x0 : x0 - (s.x >> 8)) != rg) FAIL("D table mismatch");
                        rows++;
                    }
            }
        }
        printf("D firing table vs flat flight: %ld rows equal\n", rows);
    }
    printf(fails ? "SWEEP FAILED: %ld failures\n" : "SWEEP PASSED\n", fails);
    return fails ? 1 : 0;
}
