package dev.luminate.recorder;

/** Picks which of the app's frames go into the video, to get a steady number a second. */
class FramePacer {
	private final long interval;
	private long due;

	FramePacer(int fps) {
		interval = 1_000_000_000L / fps;
	}

	/** Whether to record a frame drawn at this time, in nanoseconds. */
	boolean wants(long now) {
		if (now < due - 6_000_000L) { // The app's frames do not come at exact times.
			return false;
		}
		// Counts from when this one was due, so that a late frame does not delay the
		// ones after it. Never more than one frame behind.
		due = Math.max(due + interval, now);
		return true;
	}
}
