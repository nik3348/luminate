package dev.luminate.recorder;

import android.opengl.GLES30;

import java.nio.ByteBuffer;

/**
 * Copies a texture to the CPU without waiting for the graphics chip: request()
 * queues the copy, and take() returns it once it is done. Runs in Godot's own
 * OpenGL context, so it puts back every setting it changes.
 */
class TextureReader {
	private static final byte[] NOTHING = new byte[0];

	private int framebuffer;
	private int buffer;
	private int size;
	private long fence;

	/** Returns whether the copy was queued. An unfinished one is dropped. */
	boolean request(int texture, int width, int height) {
		if (fence != 0) {
			GLES30.glDeleteSync(fence);
			fence = 0;
		}
		int[] name = new int[1];
		if (!GLES30.glIsBuffer(buffer)) { // First use, or a new OpenGL context.
			GLES30.glGenFramebuffers(1, name, 0);
			framebuffer = name[0];
			GLES30.glGenBuffers(1, name, 0);
			buffer = name[0];
			size = 0;
		}
		int oldFramebuffer = get(GLES30.GL_READ_FRAMEBUFFER_BINDING);
		int oldBuffer = get(GLES30.GL_PIXEL_PACK_BUFFER_BINDING);
		int oldAlignment = get(GLES30.GL_PACK_ALIGNMENT);
		GLES30.glBindFramebuffer(GLES30.GL_READ_FRAMEBUFFER, framebuffer);
		GLES30.glFramebufferTexture2D(GLES30.GL_READ_FRAMEBUFFER, GLES30.GL_COLOR_ATTACHMENT0, GLES30.GL_TEXTURE_2D, texture, 0);
		boolean ready = GLES30.glCheckFramebufferStatus(GLES30.GL_READ_FRAMEBUFFER) == GLES30.GL_FRAMEBUFFER_COMPLETE;
		if (ready) {
			GLES30.glBindBuffer(GLES30.GL_PIXEL_PACK_BUFFER, buffer);
			if (size != width * height * 4) {
				size = width * height * 4;
				GLES30.glBufferData(GLES30.GL_PIXEL_PACK_BUFFER, size, null, GLES30.GL_STREAM_READ);
			}
			GLES30.glPixelStorei(GLES30.GL_PACK_ALIGNMENT, 4);
			GLES30.glReadPixels(0, 0, width, height, GLES30.GL_RGBA, GLES30.GL_UNSIGNED_BYTE, 0);
			fence = GLES30.glFenceSync(GLES30.GL_SYNC_GPU_COMMANDS_COMPLETE, 0);
			GLES30.glFlush();
		}
		GLES30.glPixelStorei(GLES30.GL_PACK_ALIGNMENT, oldAlignment);
		GLES30.glBindBuffer(GLES30.GL_PIXEL_PACK_BUFFER, oldBuffer);
		GLES30.glBindFramebuffer(GLES30.GL_READ_FRAMEBUFFER, oldFramebuffer);
		return ready && fence != 0;
	}

	/** Returns RGBA pixels, in the texture's own row order, or an empty array if not done yet. */
	byte[] take() {
		if (fence == 0) {
			return NOTHING;
		}
		int state = GLES30.glClientWaitSync(fence, 0, 0);
		if (state != GLES30.GL_ALREADY_SIGNALED && state != GLES30.GL_CONDITION_SATISFIED) {
			return NOTHING;
		}
		GLES30.glDeleteSync(fence);
		fence = 0;
		int oldBuffer = get(GLES30.GL_PIXEL_PACK_BUFFER_BINDING);
		GLES30.glBindBuffer(GLES30.GL_PIXEL_PACK_BUFFER, buffer);
		byte[] pixels = NOTHING;
		ByteBuffer mapped = (ByteBuffer) GLES30.glMapBufferRange(GLES30.GL_PIXEL_PACK_BUFFER, 0, size, GLES30.GL_MAP_READ_BIT);
		if (mapped != null) {
			pixels = new byte[size];
			mapped.get(pixels);
			GLES30.glUnmapBuffer(GLES30.GL_PIXEL_PACK_BUFFER);
		}
		GLES30.glBindBuffer(GLES30.GL_PIXEL_PACK_BUFFER, oldBuffer);
		return pixels;
	}

	private static int get(int setting) {
		int[] value = new int[1];
		GLES30.glGetIntegerv(setting, value, 0);
		return value[0];
	}
}
