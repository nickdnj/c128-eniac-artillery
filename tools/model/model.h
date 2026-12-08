/* model.h - FIRING TABLE reference model.
 * Bit-exact C copy of the 6502 game maths: RNG, terrain/round generator,
 * physics step, collision and world->screen mapping. The 6502 code in
 * src/game/ must give identical results; tests/ check that in VICE.
 * Every quantity here has the same width and rounding as on the 6502. */
#ifndef MODEL_H
#define MODEL_H
#include <stdint.h>

#define WORLD_W     320     /* world units, 25 m each */
#define NCOL        120     /* 0..79 VDC columns (2 units), 80..119 VIC (4 units) */
#define PF_TOP      176     /* first y (px) above the playfield */
#define WL          24      /* water level, px */
#define HLO         16
#define HHI         112
#define G_ACC       2816    /* gravity, 1/65536 px per step^2 */
#define SPD         19      /* speed = charge * SPD (1/256 px per step) */
#define WS          10      /* wind m/s -> 1/256 units per step */
#define MAXSTEPS    1200
#define LAND        0
#define SEA         1
#define CT_LAND     0
#define CT_WATER    1
/* hit boxes (units / px) */
#define G_BOXX 5
#define G_BOXY 10
#define G_BLAST 6
#define S_BOXX 9
#define S_BOXY 16
#define S_BLAST 9
#define PLAT 16             /* plateau half width, units */

enum { R_FLYING = 0, R_HIT = 1, R_GROUND = 2, R_WATER = 3, R_OUTL = 4, R_OUTR = 5, R_LOST = 6 };

extern const uint8_t SIN8[91];
extern const uint8_t KTAB[11 * 12];

typedef struct {
    uint16_t rng;
    uint8_t mode;           /* 0 LL, 1 SS, 2 LS, 3 SL */
    uint8_t side_t[2];      /* LAND / SEA */
    uint8_t H[NCOL];
    uint8_t ct[NCOL];
    uint16_t gx[2];         /* gun x, units */
    uint8_t gy[2];          /* base level (px): land plateau, sea WL */
    int8_t wind;            /* m/s, + blows to the right */
    uint8_t tidx;           /* temperature index 0..10 (-10..40 C) */
    uint8_t aidx;           /* base altitude index 0..6 (x250 m) */
    uint8_t island;
} Round;

typedef struct {
    int32_t x, y;           /* 24-bit, 1/256 unit / px */
    int32_t vx, vy;         /* 24-bit, 1/65536 */
    int16_t wv;             /* wind, 1/256 units/step */
    uint8_t k;
    int32_t maxv;           /* range checks */
} Shell;

uint8_t rng8(uint16_t *s);
uint8_t colof(int xu);
int col_first_unit(int c);
void gen_round(Round *r, uint16_t seed, uint8_t mode);
void gust(Round *r);
uint8_t kfor(const Round *r, int side);
void shell_init(Shell *s, const Round *r, int side, int angle, int charge);
void shell_init_raw(Shell *s, int x0u, int y0px, int dir, int angle, int charge, int wind, uint8_t k);
int phys_step(Shell *s);       /* returns 0, or -1 on a range violation */
int collide(const Round *r, const Shell *s, int side, int steps);
/* table: flat terrain at level; returns steps, *range units, *apex px */
int table_row(const Round *r, int side, int angle, int charge, int *range_u, int *apex_px);
void cell_of(int xi, int yi, int *wc, int *row, int *qbit);
#endif
