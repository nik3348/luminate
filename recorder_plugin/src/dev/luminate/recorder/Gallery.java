package dev.luminate.recorder;

import android.app.Activity;
import android.content.ActivityNotFoundException;
import android.content.ClipData;
import android.content.ContentResolver;
import android.content.ContentUris;
import android.content.ContentValues;
import android.content.Context;
import android.content.Intent;
import android.database.Cursor;
import android.net.Uri;
import android.os.Environment;
import android.provider.MediaStore;
import android.util.Log;

import org.json.JSONArray;
import org.json.JSONException;
import org.json.JSONObject;

import java.io.IOException;
import java.io.OutputStream;
import java.text.SimpleDateFormat;
import java.util.ArrayList;
import java.util.Date;
import java.util.List;
import java.util.Locale;

/**
 * The app's own videos and photos in the phone's gallery. Without extra
 * permissions, Android shows an app only what this installation of it made.
 * Methods that return a String give an empty one on success, or what went wrong.
 */
class Gallery {
	private static final String TAG = "LuminateGallery";
	private static final String GONE = "This clip no longer exists.";
	static final String VIDEOS = Environment.DIRECTORY_MOVIES + "/Luminate";
	static final String PHOTOS = Environment.DIRECTORY_PICTURES + "/Luminate";

	static String savePhoto(Context context, byte[] jpeg) {
		ContentResolver resolver = context.getContentResolver();
		Uri uri = null;
		try {
			ContentValues values = new ContentValues();
			String name = "Luminate_" + new SimpleDateFormat("yyyyMMdd_HHmmss", Locale.US).format(new Date()) + ".jpg";
			values.put(MediaStore.Images.Media.DISPLAY_NAME, name);
			values.put(MediaStore.Images.Media.MIME_TYPE, "image/jpeg");
			values.put(MediaStore.Images.Media.RELATIVE_PATH, PHOTOS);
			values.put(MediaStore.Images.Media.IS_PENDING, 1);
			uri = resolver.insert(MediaStore.Images.Media.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY), values);
			if (uri == null) {
				throw new IOException("the gallery refused it");
			}
			try (OutputStream out = resolver.openOutputStream(uri)) {
				if (out == null) {
					throw new IOException("the gallery refused it");
				}
				out.write(jpeg);
			}
			values = new ContentValues();
			values.put(MediaStore.Images.Media.IS_PENDING, 0);
			if (resolver.update(uri, values, null, null) != 1) {
				throw new IOException("the gallery refused it");
			}
			return "";
		} catch (Exception e) {
			Log.e(TAG, "Could not save a photo", e);
			if (uri != null) {
				try {
					resolver.delete(uri, null, null);
				} catch (RuntimeException ignored) { // Android removes unfinished files by itself later.
				}
			}
			return "The photo could not be saved: " + e.getMessage();
		}
	}

	/** A JSON array, newest first. */
	static String list(Context context) {
		List<JSONObject> clips = new ArrayList<>();
		add(context, clips, MediaStore.Video.Media.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY), "video", VIDEOS);
		add(context, clips, MediaStore.Images.Media.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY), "photo", PHOTOS);
		clips.sort((a, b) -> Long.compare(b.optLong("taken"), a.optLong("taken")));
		return new JSONArray(clips).toString();
	}

	private static void add(Context context, List<JSONObject> clips, Uri table, String kind, String folder) {
		boolean video = kind.equals("video");
		List<String> columns = new ArrayList<>(List.of(MediaStore.MediaColumns._ID, MediaStore.MediaColumns.DATE_ADDED));
		if (video) {
			columns.add(MediaStore.Video.Media.DURATION);
		}
		try (Cursor row = context.getContentResolver().query(table, columns.toArray(new String[0]),
				MediaStore.MediaColumns.RELATIVE_PATH + "=?", new String[] { folder + "/" }, null)) {
			while (row != null && row.moveToNext()) {
				clips.add(new JSONObject()
						.put("uri", ContentUris.withAppendedId(table, row.getLong(0)).toString())
						.put("kind", kind)
						.put("taken", row.getLong(1))
						.put("seconds", video ? row.getLong(2) / 1000.0 : 0.0));
			}
		} catch (JSONException | RuntimeException e) {
			Log.e(TAG, "Could not list " + folder, e);
		}
	}

	static String open(Activity activity, String clip) {
		Uri uri = Uri.parse(clip);
		String type = type(activity, uri);
		if (type == null) {
			return GONE;
		}
		return launch(activity, new Intent(Intent.ACTION_VIEW).setDataAndType(uri, type)
				.addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION));
	}

	static String share(Activity activity, String clip) {
		Uri uri = Uri.parse(clip);
		String type = type(activity, uri);
		if (type == null) {
			return GONE;
		}
		Intent send = new Intent(Intent.ACTION_SEND).setType(type).putExtra(Intent.EXTRA_STREAM, uri)
				.addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION);
		send.setClipData(ClipData.newRawUri("", uri)); // Gives the chooser a preview.
		return launch(activity, Intent.createChooser(send, null).addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION));
	}

	static String delete(Context context, String clip) {
		try {
			return context.getContentResolver().delete(Uri.parse(clip), null, null) > 0 ? "" : GONE;
		} catch (RuntimeException e) {
			Log.e(TAG, "Could not delete " + clip, e);
			return "Android did not allow Luminate to delete this. Delete it in your gallery.";
		}
	}

	private static String launch(Activity activity, Intent intent) {
		try {
			activity.startActivity(intent);
			return "";
		} catch (ActivityNotFoundException e) {
			return "No app on this phone can open it.";
		} catch (RuntimeException e) {
			Log.e(TAG, "Could not open another app", e);
			return "It could not be opened: " + e.getMessage();
		}
	}

	/** The type of a clip, or null if it is no longer in the gallery. */
	private static String type(Context context, Uri uri) {
		try (Cursor row = context.getContentResolver().query(uri, new String[] { MediaStore.MediaColumns.MIME_TYPE }, null, null, null)) {
			return row != null && row.moveToFirst() ? row.getString(0) : null;
		} catch (RuntimeException e) {
			Log.e(TAG, "Could not find " + uri, e);
			return null;
		}
	}
}
