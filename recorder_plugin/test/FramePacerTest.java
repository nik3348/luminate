package dev.luminate.recorder;

import java.util.Random;

/** Simulates an app that draws up to 60, 90 or 120 times a second and misses some. */
public class FramePacerTest {
	public static void main(String[] args) {
		int bad = 0;
		for (int screen : new int[] { 60, 90, 120 }) {
			for (double missed : new double[] { 0, 0.05, 0.15, 0.25 }) {
				Random random = new Random(1);
				FramePacer pacer = new FramePacer(30);
				int count = 0;
				long first = 0, last = 0, longest = 0;
				for (int i = 0; i < screen * 30; i++) {
					if (random.nextDouble() < missed) {
						continue;
					}
					long now = 5_000_000_000L + i * 1_000_000_000L / screen + (long) (random.nextGaussian() * 1_000_000);
					if (pacer.wants(now)) {
						longest = count == 0 ? 0 : Math.max(longest, now - last);
						first = count++ == 0 ? now : first;
						last = now;
					}
				}
				double fps = (count - 1) * 1e9 / (last - first);
				boolean ok = fps > 29 && fps < 30.5 && (missed > 0 || longest < 45_000_000);
				bad += ok ? 0 : 1;
				System.out.printf("%s %d a second, %.0f%% missed: %.1f recorded, longest gap %d ms%n",
						ok ? "ok  " : "BAD ", screen, missed * 100, fps, longest / 1_000_000);
			}
		}
		System.exit(bad);
	}
}
