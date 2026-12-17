/* Origami: forwards to the patched ship-gpu runtime (see build.sh), which
 * limits the desktop layer's input to the book's on-screen outline. With the
 * stock runtime the symbol is absent, so it resolves weakly to a no-op. */
#include <stdint.h>

int64_t ship_origami_set_input_rect(int64_t x, int64_t y, int64_t w, int64_t h) __attribute__((weak));

int64_t origami_surface_input(int64_t x, int64_t y, int64_t w, int64_t h) {
    if (!ship_origami_set_input_rect) return 0;
    return ship_origami_set_input_rect(x, y, w, h);
}
