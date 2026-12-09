#include "../core/scene.h"
#include <assert.h>
#include <stdio.h>
struct Stats {
  int count;
  double sum;
  Frame *frame;
};
static void inspect(void *data, double x, double y, double u, double v,
                    double width, uint32_t color) {
  struct Stats *s = data;
  Frame f = *s->frame;
  assert(isfinite(x + y + u + v + width) && width > 0 && color > 0);
  if (f.quiet)
    assert(fmax(x, u) + width <= f.w * .24 || fmin(x, u) - width >= f.w * .76 ||
           fmax(y, v) + width <= f.h * .22 || fmin(y, v) - width >= f.h * .78);
  s->count++;
  s->sum += x + y + u + v + width;
}
int main(void) {
  assert(sceneForHour(5) == AURORA && sceneForHour(6) == SNOW &&
         sceneForHour(12) == RAIN && sceneForHour(18) == LIGHTS);
  int cases = 0;
  for (int m = 0; m < 5; m++)
    for (int q = 0; q < 2; q++)
      for (int g = 0; g < 2; g++)
        for (int h = 0; h < 24; h++)
          for (int sz = 0; sz < 3; sz++) {
            Frame f = {m,
                       q,
                       g,
                       3600.25,
                       sz == 0   ? 320
                       : sz == 1 ? 1920
                                 : 3840,
                       sz == 0 ? 180 : 1080,
                       h,
                       inspect,
                       NULL};
            struct Stats s = {0, 0, &f};
            f.canvas = &s;
            drawScene(f);
            assert(s.count > 0);
            int n = s.count;
            double sum = s.sum;
            s.count = 0;
            s.sum = 0;
            drawScene(f);
            assert(n == s.count && sum == s.sum);
            f.w = 0;
            s.count = 0;
            drawScene(f);
            assert(!s.count);
            cases++;
          }
  printf("%d scene configurations passed.\n", cases);
}
