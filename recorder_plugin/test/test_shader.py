"""Runs the recorder's real shaders on a texture stored like Godot's, top row
first, and checks that the video frame is upright and shows the right part."""
import ctypes as c, pathlib, re, sys

java = (pathlib.Path(__file__).parent.parent / "src/dev/luminate/recorder/EncoderSurface.java").read_text()

def shader(name):
    body = re.search(r"String %s = (.*?);\n\tprivate" % name, java, re.S).group(1)
    return "".join(re.findall(r'"((?:[^"\\]|\\.)*)"', body)).replace("\\n", "\n").encode()

egl, gl = c.CDLL("libEGL.so.1"), c.CDLL("libGLESv2.so.2")
egl.eglGetPlatformDisplay.restype = egl.eglCreateContext.restype = c.c_void_p
egl.eglGetPlatformDisplay.argtypes = [c.c_uint, c.c_void_p, c.c_void_p]
display = c.c_void_p(egl.eglGetPlatformDisplay(0x31DD, None, None))  # Without a window.
assert egl.eglInitialize(display, None, None), "no EGL"
egl.eglBindAPI(0x30A0)
config, count = c.c_void_p(), c.c_int()
egl.eglChooseConfig(display, (c.c_int * 5)(0x3040, 0x40, 0x3033, 0, 0x3038), c.byref(config), 1, c.byref(count))
context = c.c_void_p(egl.eglCreateContext(display, config, None, (c.c_int * 3)(0x3098, 3, 0x3038)))
assert egl.eglMakeCurrent(display, None, None, context), "no context"

def texture(width, height, pixels):
    name = c.c_uint()
    gl.glGenTextures(1, c.byref(name))
    gl.glBindTexture(0x0DE1, name)
    gl.glTexImage2D(0x0DE1, 0, 0x8058, width, height, 0, 0x1908, 0x1401, pixels)
    gl.glTexParameteri(0x0DE1, 0x2801, 0x2600)
    gl.glTexParameteri(0x0DE1, 0x2800, 0x2600)
    return name

W, H, w, h = 100, 200, 50, 80
# Red tells the row and green the column, counted from the top left.
target = texture(w, h, None)
frame = c.c_uint()
gl.glGenFramebuffers(1, c.byref(frame))
gl.glBindFramebuffer(0x8D40, frame)
gl.glFramebufferTexture2D(0x8D40, 0x8CE0, 0x0DE1, target, 0)
texture(W, H, bytes(v for row in range(H) for column in range(W) for v in (row, column, 0, 255)))
program = gl.glCreateProgram()
for kind, name in ((0x8B31, "VERTEX"), (0x8B30, "FRAGMENT")):
    part = gl.glCreateShader(kind)
    gl.glShaderSource(part, 1, c.byref(c.c_char_p(shader(name))), None)
    gl.glCompileShader(part)
    gl.glAttachShader(program, part)
gl.glLinkProgram(program)
linked = c.c_int()
gl.glGetProgramiv(program, 0x8B82, c.byref(linked))
assert linked.value, "the shaders do not compile"
gl.glUseProgram(program)
gl.glViewport(0, 0, w, h)
# Rows 20 to 100 and columns 10 to 60.
gl.glUniform4f(gl.glGetUniformLocation(program, b"crop"), *map(c.c_float, (0.1, 0.1, 0.6, 0.5)))
gl.glDrawArrays(5, 0, 4)
out = (c.c_ubyte * (w * h * 4))()
gl.glReadPixels(0, 0, w, h, 0x1908, 0x1401, out)
bad = 0
# OpenGL's last row is the top of the video.
for name, x, y, column, row in (("top left", 0, h - 1, 10, 20), ("top right", w - 1, h - 1, 59, 20), ("bottom left", 0, 0, 10, 99), ("bottom right", w - 1, 0, 59, 99)):
    got = out[(y * w + x) * 4], out[(y * w + x) * 4 + 1]
    ok = abs(got[0] - row) <= 1 and abs(got[1] - column) <= 1
    bad += not ok
    print("%s the video's %s shows row %d, column %d; wanted %d, %d" % ("ok  " if ok else "BAD ", name, *got, row, column))
sys.exit(bad)
