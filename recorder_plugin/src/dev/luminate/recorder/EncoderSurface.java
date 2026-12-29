package dev.luminate.recorder;

import android.opengl.EGL14;
import android.opengl.EGLConfig;
import android.opengl.EGLContext;
import android.opengl.EGLDisplay;
import android.opengl.EGLExt;
import android.opengl.EGLSurface;
import android.opengl.GLES30;
import android.view.Surface;

/**
 * Draws Godot's textures into a video encoder. It has its own OpenGL context,
 * which shares textures with Godot's, so Godot's drawing state is untouched.
 */
class EncoderSurface {
	private static final int EGL_RECORDABLE_ANDROID = 0x3142;
	// Godot stores its pictures top row first. OpenGL draws upwards, so p.y = 1 is the top.
	private static final String VERTEX = "#version 300 es\n"
			+ "uniform vec4 crop;\n" // left, top, right, bottom, measured from the top left
			+ "out vec2 uv;\n"
			+ "void main() {\n"
			+ "  vec2 p = vec2(float(gl_VertexID & 1), float(gl_VertexID >> 1));\n"
			+ "  gl_Position = vec4(p * 2.0 - 1.0, 0.0, 1.0);\n"
			+ "  uv = vec2(mix(crop.x, crop.z, p.x), mix(crop.w, crop.y, p.y));\n"
			+ "}\n";
	private static final String FRAGMENT = "#version 300 es\n"
			+ "precision mediump float;\n"
			+ "uniform sampler2D image;\n"
			+ "in vec2 uv;\n"
			+ "out vec4 color;\n"
			+ "void main() { color = vec4(texture(image, uv).rgb, 1.0); }\n";

	private final EGLDisplay display = EGL14.eglGetCurrentDisplay();
	private final int width;
	private final int height;
	private EGLContext context = EGL14.EGL_NO_CONTEXT;
	private EGLSurface surface = EGL14.EGL_NO_SURFACE;
	private int program;
	private int cropUniform;
	private int sampler;

	EncoderSurface(Surface target, int width, int height) {
		this.width = width;
		this.height = height;
		EGLContext godot = EGL14.eglGetCurrentContext();
		if (godot.equals(EGL14.EGL_NO_CONTEXT)) {
			throw new IllegalStateException("no OpenGL context on this thread");
		}
		int[] attributes = {
			EGL14.EGL_RED_SIZE, 8, EGL14.EGL_GREEN_SIZE, 8, EGL14.EGL_BLUE_SIZE, 8, EGL14.EGL_ALPHA_SIZE, 8,
			EGL14.EGL_RENDERABLE_TYPE, EGLExt.EGL_OPENGL_ES3_BIT_KHR,
			EGL_RECORDABLE_ANDROID, 1, EGL14.EGL_NONE
		};
		EGLConfig[] configs = new EGLConfig[1];
		int[] count = new int[1];
		if (!EGL14.eglChooseConfig(display, attributes, 0, configs, 0, 1, count, 0) || count[0] == 0) {
			throw new IllegalStateException("no recordable OpenGL config");
		}
		context = EGL14.eglCreateContext(display, configs[0], godot,
				new int[] { EGL14.EGL_CONTEXT_CLIENT_VERSION, 3, EGL14.EGL_NONE }, 0);
		check(!context.equals(EGL14.EGL_NO_CONTEXT), "create context");
		surface = EGL14.eglCreateWindowSurface(display, configs[0], target, new int[] { EGL14.EGL_NONE }, 0);
		check(!surface.equals(EGL14.EGL_NO_SURFACE), "create surface");
		Previous previous = new Previous();
		try {
			check(EGL14.eglMakeCurrent(display, surface, surface, context), "make current");
			EGL14.eglSwapInterval(display, 0);
			createProgram();
		} finally {
			previous.restore();
		}
	}

	boolean draw(int texture, float left, float top, float right, float bottom, long timeNs) {
		GLES30.glFlush(); // Submit Godot's drawing before the other context reads it.
		Previous previous = new Previous();
		try {
			if (!EGL14.eglMakeCurrent(display, surface, surface, context)) {
				return false;
			}
			GLES30.glViewport(0, 0, width, height);
			GLES30.glUseProgram(program);
			GLES30.glUniform4f(cropUniform, left, top, right, bottom);
			GLES30.glActiveTexture(GLES30.GL_TEXTURE0);
			GLES30.glBindTexture(GLES30.GL_TEXTURE_2D, texture);
			GLES30.glBindSampler(0, sampler);
			GLES30.glDrawArrays(GLES30.GL_TRIANGLE_STRIP, 0, 4);
			EGLExt.eglPresentationTimeANDROID(display, surface, timeNs);
			return EGL14.eglSwapBuffers(display, surface);
		} finally {
			previous.restore();
		}
	}

	void release() {
		if (!surface.equals(EGL14.EGL_NO_SURFACE)) {
			EGL14.eglDestroySurface(display, surface);
			surface = EGL14.EGL_NO_SURFACE;
		}
		if (!context.equals(EGL14.EGL_NO_CONTEXT)) {
			EGL14.eglDestroyContext(display, context);
			context = EGL14.EGL_NO_CONTEXT;
		}
	}

	private void createProgram() {
		program = GLES30.glCreateProgram();
		for (int type : new int[] { GLES30.GL_VERTEX_SHADER, GLES30.GL_FRAGMENT_SHADER }) {
			int shader = GLES30.glCreateShader(type);
			GLES30.glShaderSource(shader, type == GLES30.GL_VERTEX_SHADER ? VERTEX : FRAGMENT);
			GLES30.glCompileShader(shader);
			GLES30.glAttachShader(program, shader);
		}
		GLES30.glLinkProgram(program);
		int[] linked = new int[1];
		GLES30.glGetProgramiv(program, GLES30.GL_LINK_STATUS, linked, 0);
		if (linked[0] == 0) {
			throw new IllegalStateException("shader: " + GLES30.glGetProgramInfoLog(program));
		}
		cropUniform = GLES30.glGetUniformLocation(program, "crop");
		int[] samplers = new int[1];
		GLES30.glGenSamplers(1, samplers, 0);
		sampler = samplers[0];
		GLES30.glSamplerParameteri(sampler, GLES30.GL_TEXTURE_MIN_FILTER, GLES30.GL_LINEAR);
		GLES30.glSamplerParameteri(sampler, GLES30.GL_TEXTURE_MAG_FILTER, GLES30.GL_LINEAR);
		GLES30.glSamplerParameteri(sampler, GLES30.GL_TEXTURE_WRAP_S, GLES30.GL_CLAMP_TO_EDGE);
		GLES30.glSamplerParameteri(sampler, GLES30.GL_TEXTURE_WRAP_T, GLES30.GL_CLAMP_TO_EDGE);
	}

	private void check(boolean ok, String step) {
		if (!ok) {
			int error = EGL14.eglGetError();
			release();
			throw new IllegalStateException(step + " failed, EGL error 0x" + Integer.toHexString(error));
		}
	}

	/** Remembers Godot's context so that it can be put back. */
	private class Previous {
		final EGLContext context = EGL14.eglGetCurrentContext();
		final EGLSurface draw = EGL14.eglGetCurrentSurface(EGL14.EGL_DRAW);
		final EGLSurface read = EGL14.eglGetCurrentSurface(EGL14.EGL_READ);

		void restore() {
			EGL14.eglMakeCurrent(display, draw, read, context);
		}
	}
}
