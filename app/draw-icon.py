import math, cairocffi as cairo, sys
S = 1024
surf = cairo.ImageSurface(cairo.FORMAT_ARGB32, S, S)
c = cairo.Context(surf)
def rrect(x, y, w, h, r):
    c.new_sub_path()
    c.arc(x+w-r, y+r, r, -math.pi/2, 0); c.arc(x+w-r, y+h-r, r, 0, math.pi/2)
    c.arc(x+r, y+h-r, r, math.pi/2, math.pi); c.arc(x+r, y+r, r, math.pi, 1.5*math.pi); c.close_path()
# macOS-style rounded square, deep night gradient
m = 100; rrect(m, m, S-2*m, S-2*m, 185)
g = cairo.LinearGradient(0, m, 0, S-m); g.add_color_stop_rgb(0, .10, .12, .24); g.add_color_stop_rgb(1, .03, .03, .09)
c.set_source(g); c.fill_preserve(); c.clip()
cx, cy, R = S/2, S/2 + 18, 330
# soft shadow under the disc
for i in range(24):
    c.arc(cx, cy+22, R+10-i, 0, 2*math.pi); c.set_source_rgba(0, 0, 0, .018); c.fill()
# disc body: silver radial
g = cairo.RadialGradient(cx-90, cy-110, 30, cx, cy, R)
g.add_color_stop_rgb(0, .97, .97, .99); g.add_color_stop_rgb(.6, .78, .80, .86); g.add_color_stop_rgb(1, .55, .58, .66)
c.arc(cx, cy, R, 0, 2*math.pi); c.set_source(g); c.fill()
# prism sheen: thin rainbow wedges sweeping across the disc
hues = [(1,.25,.35),(1,.6,.2),(1,.9,.25),(.3,.9,.5),(.25,.65,1),(.6,.4,1)]
c.save(); c.arc(cx, cy, R-4, 0, 2*math.pi); c.clip()
for k, col in enumerate(hues):
    a0 = -2.25 + k*0.085
    c.move_to(cx, cy); c.arc(cx, cy, R, a0, a0+0.085); c.close_path()
    c.set_source_rgba(*col, .55); c.fill()
for k, col in enumerate(hues):
    a0 = 0.9 + k*0.07
    c.move_to(cx, cy); c.arc(cx, cy, R, a0, a0+0.07); c.close_path()
    c.set_source_rgba(*col, .35); c.fill()
c.restore()
# fine grooves
for r in range(130, R-8, 9):
    c.arc(cx, cy, r, 0, 2*math.pi); c.set_source_rgba(1, 1, 1, .07); c.set_line_width(1.2); c.stroke()
# rim
c.arc(cx, cy, R, 0, 2*math.pi); c.set_source_rgba(1,1,1,.55); c.set_line_width(3); c.stroke()
# hub
c.arc(cx, cy, 118, 0, 2*math.pi); c.set_source_rgba(.85,.87,.92,.95); c.fill()
c.arc(cx, cy, 118, 0, 2*math.pi); c.set_source_rgba(.4,.42,.5,.6); c.set_line_width(2); c.stroke()
c.arc(cx, cy, 48, 0, 2*math.pi); g = cairo.LinearGradient(0, m, 0, S-m); g.add_color_stop_rgb(0, .10, .12, .24); g.add_color_stop_rgb(1, .03, .03, .09); c.set_source(g); c.fill()
# four-point star, upper right, glowing
sx, sy = cx + 255, cy - 265
glow = cairo.RadialGradient(sx, sy, 0, sx, sy, 150)
glow.add_color_stop_rgba(0, 1, .95, .75, .45); glow.add_color_stop_rgba(.35, 1, .93, .7, .14); glow.add_color_stop_rgba(1, 1, .9, .7, 0)
c.arc(sx, sy, 150, 0, 2*math.pi); c.set_source(glow); c.fill()
def star(x, y, big, small):
    c.move_to(x, y-big)
    for i in range(1, 8):
        ang = -math.pi/2 + i*math.pi/4
        r = big if i % 2 == 0 else small
        c.line_to(x + r*math.cos(ang), y + r*math.sin(ang))
    c.close_path()
star(sx, sy, 105, 22); c.set_source_rgb(1, .97, .86); c.fill()
star(cx - 300, cy + 250, 34, 8); c.set_source_rgba(1, .97, .86, .8); c.fill()
surf.write_to_png(sys.argv[1])
