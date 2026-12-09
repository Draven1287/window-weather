#ifndef WINDOW_WEATHER_SCENE_H
#define WINDOW_WEATHER_SCENE_H
#include <math.h>
#include <stdint.h>
enum { SNOW, RAIN, AURORA, LIGHTS, DAYLIGHT };
static int sceneForHour(int hour) {
  return hour < 6 ? AURORA : hour < 12 ? SNOW : hour < 18 ? RAIN : LIGHTS;
}
typedef void (*Stroke)(void *, double, double, double, double, double,
                       uint32_t);
static double noise(unsigned i) {
  i ^= i >> 16;
  i *= 0x85ebca6bU;
  i ^= i >> 13;
  i *= 0xc2b2ae35U;
  i ^= i >> 16;
  return (i + .5) / 4294967296.;
}
static double wrap(double x, double m) { return x - floor(x / m) * m; }
typedef struct {
  int scene, quiet, gentle;
  double t, w, h;
  int hour;
  Stroke stroke;
  void *canvas;
} Frame;
static void mark(Frame f, double x, double y, double u, double v, double width,
                 uint32_t rgb) {
  if (f.quiet && fmax(x, u) + width > f.w * .24 &&
      fmin(x, u) - width < f.w * .76 && fmax(y, v) + width > f.h * .22 &&
      fmin(y, v) - width < f.h * .78)
    return;
  f.stroke(f.canvas, x, y, u, v, width, rgb);
}
static void drawScene(Frame f) {
  if (f.w <= 0 || f.h <= 0)
    return;
  int mode = f.scene == DAYLIGHT ? sceneForHour(f.hour) : f.scene;
  double t = f.t * (f.gentle ? .40 : 1);
  if (mode == AURORA) {
    for (int band = 0; band < 10; band++) {
      uint32_t ink = band < 5 ? 0x6cbba8 : 0x9590c4;
      for (int j = 0; j < 64; j++) {
        double x = j * f.w / 64, u = (j + 1) * f.w / 64;
        double y = f.h * (.12 + .06 * sin(j * .095 + t * .14) +
                          .024 * cos(j * .18 - t * .09)) +
                   band * 2.3;
        double v = f.h * (.12 + .06 * sin((j + 1) * .095 + t * .14) +
                          .024 * cos((j + 1) * .18 - t * .09)) +
                   band * 2.3;
        mark(f, x, y, u, v, 1.4, ink);
      }
    }
    return;
  }
  if (mode == LIGHTS) {
    for (int j = 0; j < 80; j++) {
      double x = f.w * j / 80., u = f.w * (j + 1) / 80.;
      double y = 10 + 22 * fabs(sin(j * .07854)),
             v = 10 + 22 * fabs(sin((j + 1) * .07854));
      mark(f, x, y, u, v, 1.5, 0x688983);
      if (j % 3 == 1) {
        double r = 3.4 + 1.2 * sin(t * .9 + j);
        mark(f, x, y + 2, x, y + 6, r, j % 2 ? 0xffc780 : 0x9ddad1);
      }
    }
    return;
  }
  for (unsigned i = 0; i < (f.gentle ? 48u : 95u); i++) {
    double a = noise(i * 4 + 1), b = noise(i * 4 + 2), z = noise(i * 4 + 3);
    double y =
        wrap(b * (f.h + 20) + t * (mode == RAIN ? 165 + 95 * z : 17 + 28 * z),
             f.h + 20) -
        10;
    double x = wrap(
        a * f.w + (mode == RAIN ? -29 * t : 13 * sin(t * .34 + 6 * b) + 4 * t),
        f.w);
    if (mode == RAIN)
      mark(f, x, y, x - 2, y + 9 + 5 * z, 1 + z, 0x9ccadd);
    else
      mark(f, x, y, x + .1, y + .1, 1.6 + 3 * z, z > .5 ? 0xe7f3ef : 0xb1ccd0);
  }
}
#endif
