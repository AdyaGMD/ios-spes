"""0172: the row composer of several display layers, compiled from the patch itself (ASan/UBSan)."""
import pathlib
import subprocess
import tempfile
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[1]
PATCH = ROOT / "xnu/patches/0172-spes-display-layer-blending.patch"

MAIN = r"""
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
%s
#define CHECK(c) do { if (!(c)) { printf("line %%d: %%s\n", __LINE__, #c); exit(1); } } while (0)
static uint32_t ref(uint32_t s, uint32_t d) {
	uint32_t a = 255 - (s >> 24), r = 0xff000000u;
	for (int k = 0; k < 24; k += 8) {
		uint32_t v = ((s >> k) & 255) + (((d >> k) & 255) * a * 2 + 255) / 510;
		r |= (v > 255 ? 255 : v) << k;
	}
	return r;
}
int main(void) {
	srand(1);
	for (int i = 0; i < 3000000; i++) {     /* any source, premultiplied or not */
		uint32_t s = (uint32_t)rand() * 2654435761u, d = (uint32_t)rand() * 2246822519u;
		CHECK(sweet_fb_over(s, d) == ref(s, d));
	}
	enum { W = 45, H = 60, PW = 40, OX = 4, GW = 20, GH = 10 };
	uint32_t *ui = (uint32_t *)calloc(W * H, 4), *game = (uint32_t *)calloc(GW * GH, 4), *row = (uint32_t *)malloc(PW * 4);
	for (int y = 0; y < H; y++) for (int x = 0; x < W; x++)
		ui[y * W + x] = y < 10 ? 0xff0000ffu : y == 20 ? 0x80400000u : 0;
	for (int y = 0; y < GH; y++) for (int x = 0; x < GW; x++) game[y * GW + x] = 0x00000100u * y + x;
	struct sweet_fb_layer l[2] = {
		{ (uint8_t *)game, GW * 4, GW, GH, 0, 0, GW, GH, 0, 10, 40, 40 },
		{ (uint8_t *)ui, W * 4, W, H, 0, 0, W, H, 0, 0, W, H } };
	for (int y = 0; y < H; y++) {
		sweet_fb_compose_row(row, PW, OX, y, l, 2);
		for (int x = 0; x < PW; x++) {
			int lx = x + OX;
			uint32_t g = y >= 10 && y < 50 && lx < 40 ? 0x100u * ((y - 10) / 4) + lx / 2 : 0xff000000u;
			uint32_t want = y < 10 ? 0xff0000ffu : y == 20 ? ref(0x80400000u, g) : g;
			CHECK(row[x] == want);
		}
	}
	/* Rectangles that hang off every edge, or claim more than the surface has, stay in bounds. */
	for (int i = 0; i < 200000; i++) {
		struct sweet_fb_layer r = { (uint8_t *)game, GW * 4, GW, GH, rand() %% 30 - 5, rand() %% 20 - 5,
			rand() %% 60 - 5, rand() %% 60 - 5, rand() %% 120 - 60, rand() %% 120 - 60, rand() %% 120 - 5, rand() %% 120 - 5 };
		struct sweet_fb_layer two[2] = { r, r };
		sweet_fb_compose_row(row, PW, OX, rand() %% H, two, 2);
	}
	free(ui); free(game); free(row);
	puts("ok");
	return 0;
}
"""


class Compose(unittest.TestCase):
    def test_compose(self):
        added = [l[1:] for l in PATCH.read_text().splitlines() if l.startswith("+")]
        start = next(i for i, l in enumerate(added) if "[compose]" in l)
        end = next(i for i, l in enumerate(added) if "[/compose]" in l)
        with tempfile.TemporaryDirectory() as d:
            src, exe = pathlib.Path(d, "t.cpp"), pathlib.Path(d, "t")
            src.write_text(MAIN % "\n".join(added[start:end]))
            subprocess.run(["clang++", "-O1", "-g", "-Wall", "-Werror", "-fsanitize=address,undefined",
                            "-fno-sanitize-recover=all", src, "-o", exe], check=True)
            out = subprocess.run([exe], capture_output=True, text=True)
            self.assertEqual(out.stdout, "ok\n", out.stdout + out.stderr)


if __name__ == "__main__":
    unittest.main()
