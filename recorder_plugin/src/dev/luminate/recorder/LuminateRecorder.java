package dev.luminate.recorder;

import android.content.ContentResolver;
import android.content.ContentValues;
import android.content.Context;
import android.media.MediaRecorder;
import android.net.Uri;
import android.os.Build;
import android.os.ParcelFileDescriptor;
import android.provider.MediaStore;
import android.util.Log;

import org.godotengine.godot.Godot;
import org.godotengine.godot.plugin.GodotPlugin;
import org.godotengine.godot.plugin.SignalInfo;
import org.godotengine.godot.plugin.UsedByGodot;

import java.text.SimpleDateFormat;
import java.util.Collections;
import java.util.Date;
import java.util.Locale;
import java.util.Set;

/**
 * Records a Godot texture plus microphone sound to an MP4 in Movies/Luminate.
 *
 * Everything here is called from GDScript. With Godot's OpenGL
 * renderer that is the render thread, where Godot's EGL context is current.
 */
public class LuminateRecorder extends GodotPlugin {
	private static final String TAG = "LuminateRecorder";
	private static final SignalInfo FINISHED = new SignalInfo("finished", String.class);
	private static final int FPS = 30;

	private MediaRecorder recorder;
	private ParcelFileDescriptor file;
	private Uri uri;
	private EncoderSurface surface;
	private FramePacer pacer;
	private int frames;
	private long late; // Nanoseconds from the camera to the frames.
	private long started;
	private boolean inBackground;
	private Thread finishing;
	private final TextureReader reader = new TextureReader();

	public LuminateRecorder(Godot godot) {
		super(godot);
	}

	@Override
	public String getPluginName() {
		return "LuminateRecorder";
	}

	@Override
	public Set<SignalInfo> getPluginSignals() {
		return Collections.singleton(FINISHED);
	}

	/**
	 * Returns an empty string on success, or what went wrong. The frames show the camera's
	 * pictures `lateMs` after they came, which is made up for, so that they fit the sound.
	 */
	@UsedByGodot
	public synchronized String start(int width, int height, int lateMs) {
		if (recorder != null) {
			return "Already recording.";
		}
		if (inBackground) { // Nothing would stop it there.
			return "Luminate is not on screen.";
		}
		releaseSurface(); // Left over if the app was paused while recording.
		try {
			Context context = getActivity();
			ContentValues values = new ContentValues();
			String name = "Luminate_" + new SimpleDateFormat("yyyyMMdd_HHmmss", Locale.US).format(new Date()) + ".mp4";
			values.put(MediaStore.Video.Media.DISPLAY_NAME, name);
			values.put(MediaStore.Video.Media.MIME_TYPE, "video/mp4");
			values.put(MediaStore.Video.Media.RELATIVE_PATH, Gallery.VIDEOS);
			values.put(MediaStore.Video.Media.IS_PENDING, 1);
			ContentResolver resolver = context.getContentResolver();
			uri = resolver.insert(MediaStore.Video.Media.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY), values);
			file = resolver.openFileDescriptor(uri, "rw");

			recorder = Build.VERSION.SDK_INT >= 31 ? new MediaRecorder(context) : new MediaRecorder();
			recorder.setAudioSource(MediaRecorder.AudioSource.CAMCORDER);
			recorder.setVideoSource(MediaRecorder.VideoSource.SURFACE);
			recorder.setOutputFormat(MediaRecorder.OutputFormat.MPEG_4);
			recorder.setOutputFile(file.getFileDescriptor());
			recorder.setVideoEncoder(MediaRecorder.VideoEncoder.H264);
			recorder.setVideoSize(width, height);
			recorder.setVideoFrameRate(FPS);
			recorder.setVideoEncodingBitRate(12_000_000);
			recorder.setAudioEncoder(MediaRecorder.AudioEncoder.AAC);
			recorder.setAudioSamplingRate(48_000);
			recorder.setAudioEncodingBitRate(192_000);
			recorder.setOnErrorListener((ending, what, extra) -> stopEarly(ending, what, extra));
			recorder.setOnInfoListener((ending, what, extra) -> {
				if (what == MediaRecorder.MEDIA_RECORDER_INFO_MAX_FILESIZE_REACHED) {
					stopEarly(ending, what, extra);
				}
			});
			recorder.prepare();
			surface = new EncoderSurface(recorder.getSurface(), width, height);
			recorder.start();
			started = System.nanoTime();
			late = lateMs * 1_000_000L;
			pacer = new FramePacer(FPS);
			frames = 0;
			return "";
		} catch (Exception e) {
			Log.e(TAG, "Could not start recording", e);
			releaseSurface();
			if (recorder != null) {
				recorder.release();
				recorder = null;
			}
			closeFile(file, uri, false);
			file = null;
			uri = null;
			return "Could not start recording: " + e.getMessage();
		}
	}

	/** Adds the given part of an OpenGL texture as a frame, at most FPS times a second. */
	@UsedByGodot
	public synchronized void frame(long texture, float left, float top, float right, float bottom) {
		if (recorder == null || surface == null) {
			return;
		}
		long now = System.nanoTime(); // The clock MediaRecorder uses to align sound.
		long taken = now - late;
		if (taken < started || !pacer.wants(now)) { // The first ones are from before the sound.
			return;
		}
		if (surface.draw((int) texture, left, top, right, bottom, taken)) {
			frames++;
		}
	}

	/** Starts copying an OpenGL texture's pixels. Returns whether that worked. */
	@UsedByGodot
	public boolean requestPixels(long texture, int width, int height) {
		return reader.request((int) texture, width, height);
	}

	/** Returns the requested pixels, or an empty array while they are not ready. */
	@UsedByGodot
	public byte[] takePixels() {
		return reader.take();
	}

	/** The gallery. See Gallery for what these return. */
	@UsedByGodot
	public String savePhoto(byte[] jpeg) {
		return Gallery.savePhoto(getActivity(), jpeg);
	}

	@UsedByGodot
	public String listClips() {
		return Gallery.list(getActivity());
	}

	@UsedByGodot
	public String openClip(String uri) {
		return Gallery.open(getActivity(), uri);
	}

	@UsedByGodot
	public String shareClip(String uri) {
		return Gallery.share(getActivity(), uri);
	}

	@UsedByGodot
	public String deleteClip(String uri) {
		return Gallery.delete(getActivity(), uri);
	}

	@UsedByGodot
	public synchronized void stop() {
		releaseSurface();
		finish("");
	}

	/** Leaving the app ends the recording and keeps what was filmed. */
	@Override
	public synchronized void onMainPause() {
		inBackground = true;
		finish(""); // Not the render thread, so the surface is released later.
	}

	@Override
	public synchronized void onMainResume() {
		inBackground = false;
	}

	/** Closing the app kills it at once, so the file must be complete before. */
	@Override
	public void onGodotTerminating() {
		Thread last;
		synchronized (this) {
			finish("");
			last = finishing;
		}
		if (last != null) {
			try {
				last.join(3000);
			} catch (InterruptedException e) {
				Thread.currentThread().interrupt();
			}
		}
	}

	private synchronized void stopEarly(MediaRecorder ending, int what, int extra) {
		Log.e(TAG, "The recorder reported " + what + ", " + extra);
		if (ending == recorder) {
			finish("The recording stopped early. Is the phone's storage full?");
		}
	}

	/** Finalises the file in the background, because it can take a moment. */
	private void finish(final String problem) {
		if (recorder == null) {
			return;
		}
		final MediaRecorder ending = recorder;
		final ParcelFileDescriptor endingFile = file;
		final Uri endingUri = uri;
		recorder = null; // From here on, a new recording may start.
		file = null;
		uri = null;
		final int filmed = frames;
		Log.i(TAG, "Stopping after " + filmed + " frames");
		finishing = new Thread(() -> {
			boolean saved = true;
			try {
				ending.stop();
			} catch (RuntimeException e) { // Thrown when nothing was recorded.
				Log.e(TAG, "Could not finish the recording", e);
				saved = false;
			}
			ending.release();
			boolean closed = closeFile(endingFile, endingUri, saved);
			emitSignal(FINISHED, !saved ? (filmed < 2 ? "Nothing was recorded." : "The video could not be saved. Is the phone's storage full?")
					: closed ? problem : "The video could not be saved to the gallery.");
		}, "LuminateRecorderStop");
		finishing.start();
	}

	/** Publishes the video to the gallery, or deletes it. Returns whether that worked. */
	private boolean closeFile(ParcelFileDescriptor file, Uri uri, boolean keep) {
		try {
			if (file != null) {
				Log.i(TAG, (keep ? "Saving " : "Discarding ") + uri + ", " + file.getStatSize() + " bytes");
				file.close();
			}
			if (uri != null) {
				ContentResolver resolver = getActivity().getContentResolver();
				if (keep) {
					ContentValues values = new ContentValues();
					values.put(MediaStore.Video.Media.IS_PENDING, 0);
					return resolver.update(uri, values, null, null) == 1;
				} else {
					resolver.delete(uri, null, null);
				}
			}
		} catch (Exception e) {
			Log.e(TAG, "Could not finalise the file", e);
			return false;
		}
		return true;
	}

	private void releaseSurface() {
		if (surface != null) {
			surface.release();
			surface = null;
		}
	}
}
