/* cli.c - reference answers for the tests.
 *  model gen SEED MODE            -> round as key=value lines
 *  model fly SEED MODE SIDE A C [WIND]  -> steps, result, landing xi yi
 *  model table SEED MODE SIDE C [WIND]  -> 8 rows: elev steps range apex
 *  model raw X0 Y0 DIR A C WIND K N     -> state after N steps (hex) */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "model.h"

static void load(Round *r, char **v, int wind_i, int argc)
{
    gen_round(r, (uint16_t)strtol(v[2], 0, 0), (uint8_t)atoi(v[3]));
    if (argc > wind_i) r->wind = (int8_t)atoi(v[wind_i]);
}

int main(int argc, char **argv)
{
    Round r; Shell s; int i;
    if (argc < 2) return 1;
    if (!strcmp(argv[1], "gen")) {
        load(&r, argv, 99, 0);
        printf("t0=%d\nt1=%d\nrng=%u\nwind=%d\ntidx=%d\naidx=%d\nisland=%d\ngx0=%d\ngx1=%d\ngy0=%d\ngy1=%d\nH=", r.side_t[0], r.side_t[1], r.rng, r.wind, r.tidx, r.aidx, r.island, r.gx[0], r.gx[1], r.gy[0], r.gy[1]);
        for (i = 0; i < NCOL; i++) printf("%d%s", r.H[i], i < NCOL - 1 ? "," : "\n");
        printf("ct=");
        for (i = 0; i < NCOL; i++) printf("%d%s", r.ct[i], i < NCOL - 1 ? "," : "\n");
        printf("k0=%d\nk1=%d\n", kfor(&r, 0), kfor(&r, 1));
    } else if (!strcmp(argv[1], "fly")) {
        int side = atoi(argv[4]), res = 0, t;
        load(&r, argv, 7, argc);
        shell_init(&s, &r, side, atoi(argv[5]), atoi(argv[6]));
        for (t = 1; ; t++) {
            if (phys_step(&s)) { res = -1; break; }
            if ((res = collide(&r, &s, side, t))) break;
        }
        printf("steps=%d\nresult=%d\nxi=%d\nyi=%d\n", t, res, (int)(s.x >> 8), (int)(s.y >> 8));
    } else if (!strcmp(argv[1], "table")) {
        int side = atoi(argv[4]), ch = atoi(argv[5]), rg, ap, st;
        load(&r, argv, 6, argc);
        for (i = 1; i <= 8; i++) {
            st = table_row(&r, side, i * 10, ch, &rg, &ap);
            printf("%d %d %d %d\n", i * 10, st, rg, ap);
        }
    } else if (!strcmp(argv[1], "sweep")) {
        /* sweep A0 A1 C0 C1 WIND K DIR(0 right,1 left) Y0: like the 6502
         * sweep hook: from x=160, until y < 0 or MAXSTEPS. */
        int a0 = atoi(argv[2]), a1 = atoi(argv[3]), c0 = atoi(argv[4]), c1 = atoi(argv[5]);
        int wind = atoi(argv[6]), k = atoi(argv[7]), dir = atoi(argv[8]) ? -1 : 1, y0 = atoi(argv[9]);
        int a, c, t;
        for (a = a0; a <= a1; a++)
            for (c = c0; c <= c1; c++) {
                shell_init_raw(&s, 160, y0, dir, a, c, wind, (uint8_t)k);
                for (t = 1; ; t++) {
                    phys_step(&s);
                    if (s.y < 0 || t >= MAXSTEPS) break;
                }
                printf("%d %06x %06x\n", t, s.x & 0xFFFFFF, s.y & 0xFFFFFF);
            }
    } else if (!strcmp(argv[1], "flyr")) {
        /* flyr SIDE A C < round (key=value lines as 'gen' prints, incl. H, ct) */
        char line[4096]; int side = atoi(argv[2]), res = 0, t;
        memset(&r, 0, sizeof r);
        while (fgets(line, sizeof line, stdin)) {
            char *v = strchr(line, '='); if (!v) continue; *v++ = 0;
            if (!strcmp(line, "mode")) { r.mode = atoi(v); }
            else if (!strcmp(line, "t0")) r.side_t[0] = atoi(v);
            else if (!strcmp(line, "t1")) r.side_t[1] = atoi(v);
            else if (!strcmp(line, "wind")) r.wind = atoi(v);
            else if (!strcmp(line, "tidx")) r.tidx = atoi(v);
            else if (!strcmp(line, "aidx")) r.aidx = atoi(v);
            else if (!strcmp(line, "gx0")) r.gx[0] = atoi(v);
            else if (!strcmp(line, "gx1")) r.gx[1] = atoi(v);
            else if (!strcmp(line, "gy0")) r.gy[0] = atoi(v);
            else if (!strcmp(line, "gy1")) r.gy[1] = atoi(v);
            else if (!strcmp(line, "H") || !strcmp(line, "ct")) {
                uint8_t *dst = line[0] == 'H' ? r.H : r.ct; char *p = v;
                for (i = 0; i < NCOL; i++) { dst[i] = (uint8_t)strtol(p, &p, 10); if (*p == ',') p++; }
            }
        }
        if (!strcmp(argv[3], "all")) {
            /* every angle x charge: a c result xi yi steps maxy vdc vic */
            int a, c;
            for (a = 0; a <= 90; a++)
                for (c = 20; c <= 99; c++) {
                    int maxy = 0, onv = 0, oni = 0;
                    shell_init(&s, &r, side, a, c);
                    for (t = 1; ; t++) {
                        phys_step(&s);
                        if ((res = collide(&r, &s, side, t))) break;
                        if ((s.y >> 8) > maxy) maxy = s.y >> 8;
                        if ((s.x >> 8) < 160) onv = 1; else oni = 1;
                    }
                    printf("%d %d %d %d %d %d %d %d %d\n", a, c, res, (int)(s.x >> 8), (int)(s.y >> 8), t, maxy, onv, oni);
                }
            return 0;
        }
        shell_init(&s, &r, side, atoi(argv[3]), atoi(argv[4]));
        printf("cells=");
        for (t = 1; ; t++) {
            if (phys_step(&s)) { res = -1; break; }
            if ((res = collide(&r, &s, side, t))) break;
            if ((s.y >> 8) >= 0 && (s.y >> 8) < PF_TOP) {
                int wc, row, q; cell_of(s.x >> 8, s.y >> 8, &wc, &row, &q);
                printf("%d:%d:%d,", wc, row, q);
            }
        }
        printf("\nsteps=%d\nresult=%d\nxi=%d\nyi=%d\n", t, res, (int)(s.x >> 8), (int)(s.y >> 8));
    } else if (!strcmp(argv[1], "raw")) {
        int n = atoi(argv[9]);
        shell_init_raw(&s, atoi(argv[2]), atoi(argv[3]), atoi(argv[4]), atoi(argv[5]), atoi(argv[6]), atoi(argv[7]), (uint8_t)atoi(argv[8]));
        for (i = 0; i < n; i++) phys_step(&s);
        printf("%06x %06x %06x %06x\n", s.x & 0xFFFFFF, s.y & 0xFFFFFF, s.vx & 0xFFFFFF, s.vy & 0xFFFFFF);
    }
    return 0;
}
