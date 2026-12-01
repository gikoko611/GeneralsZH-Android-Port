/*
 * Android content manager for user-owned Generals Zero Hour mods and maps.
 * Imported files are copied out of SAF's temporary content:// URI into the
 * game's external-files working directory so the native engine can open them.
 */
package com.generalsx.zerohour;

import android.app.Activity;
import android.app.AlertDialog;
import android.content.Intent;
import android.net.Uri;
import android.os.Bundle;
import android.view.View;
import android.widget.LinearLayout;
import android.widget.TextView;
import android.widget.Toast;

import java.io.File;
import java.io.FileInputStream;
import java.io.FileOutputStream;
import java.io.InputStream;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.Comparator;

public class ContentManagerActivity extends Activity {
    private static final int PICK_MOD = 7101;
    private static final int PICK_MAP = 7102;
    static final String PREF_ACTIVE_MOD = "active_mod_relative_path";

    private File root;
    private TextView status;

    @Override protected void attachBaseContext(android.content.Context base) {
        super.attachBaseContext(LocaleHelper.wrap(base));
    }

    @Override protected void onCreate(Bundle state) {
        super.onCreate(state);
        // Match the native engine's Android user-data path (also used by DataPackInstaller).
        root = DataPackInstaller.userDataDir();
        if (root == null || (!root.isDirectory() && !root.mkdirs())) {
            Toast.makeText(this, "Game data storage is unavailable", Toast.LENGTH_LONG).show();
            finish();
            return;
        }
        buildUi();
    }

    @Override protected void onResume() {
        super.onResume();
        refresh();
    }

    private void buildUi() {
        LinearLayout page = new LinearLayout(this);
        page.setOrientation(LinearLayout.VERTICAL);
        page.setPadding(UiKit.dp(this, 18), UiKit.dp(this, 12),
            UiKit.dp(this, 18), UiKit.dp(this, 18));
        page.setBackgroundColor(UiKit.color(this, R.color.gzh_background));
        UiKit.appBar(page, getString(R.string.setup_window_title),
            "Mods & Maps", R.drawable.ic_gzh_folder, null, null);

        status = UiKit.body(page, null);
        status.setTextIsSelectable(true);
        UiKit.button(page, UiKit.BTN_PRIMARY, R.drawable.ic_gzh_download,
            "Game Data & Community Maps", () ->
                startActivity(new Intent(this, GeneralsOnlineActivity.class)));
        UiKit.button(page, UiKit.BTN_PRIMARY, R.drawable.ic_gzh_folder,
            "Import .BIG mod", () -> openPicker(PICK_MOD));
        UiKit.button(page, UiKit.BTN_TONAL, R.drawable.ic_gzh_folder,
            "Choose active mod", this::chooseMod);
        UiKit.button(page, UiKit.BTN_TONAL, R.drawable.ic_gzh_broom,
            "Disable active mod", this::disableMod);
        UiKit.button(page, UiKit.BTN_PRIMARY, R.drawable.ic_gzh_folder,
            "Import .MAP file", () -> openPicker(PICK_MAP));
        UiKit.button(page, UiKit.BTN_TONAL, R.drawable.ic_gzh_doc,
            "Refresh content list", this::refresh);
        setContentView(page);
        refresh();
    }

    private void openPicker(int request) {
        Intent i = new Intent(Intent.ACTION_OPEN_DOCUMENT);
        i.addCategory(Intent.CATEGORY_OPENABLE);
        i.setType("*/*");
        i.putExtra(Intent.EXTRA_MIME_TYPES, new String[] {
            "application/octet-stream", "application/x-archive", "application/zip"
        });
        i.addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION);
        try { startActivityForResult(i, request); }
        catch (Exception e) { toast("No file picker available: " + e.getMessage()); }
    }

    @Override protected void onActivityResult(int request, int result, Intent data) {
        super.onActivityResult(request, result, data);
        if (result != RESULT_OK || data == null || data.getData() == null) return;
        Uri uri = data.getData();
        String name = queryDisplayName(uri);
        String lower = name.toLowerCase(java.util.Locale.ROOT);
        boolean mod = request == PICK_MOD;
        if (mod && !lower.endsWith(".big")) {
            toast("Please select a .big archive");
            return;
        }
        if (request == PICK_MAP && !lower.endsWith(".map")) {
            toast("Please select a .map file");
            return;
        }
        if (request != PICK_MOD && request != PICK_MAP) return;

        File folder = new File(root, mod ? "Mods" : "Maps");
        if (!folder.exists() && !folder.mkdirs()) {
            toast("Cannot create " + folder.getName() + " folder");
            return;
        }
        File target = new File(folder, safeName(name));
        try (InputStream in = getContentResolver().openInputStream(uri);
             FileOutputStream out = new FileOutputStream(target, false)) {
            if (in == null) throw new java.io.IOException("Cannot read selected file");
            byte[] buffer = new byte[64 * 1024];
            int n;
            while ((n = in.read(buffer)) != -1) out.write(buffer, 0, n);
            if (mod) {
                String relative = "Mods/" + target.getName();
                getSharedPreferences(SetupActivity.PREFS_NAME, MODE_PRIVATE).edit()
                    .putString(PREF_ACTIVE_MOD, relative).apply();
            }
            toast("Imported: " + target.getName());
            refresh();
        } catch (Exception e) {
            // Remove a partial copy so the engine never sees a truncated archive.
            target.delete();
            toast("Import failed: " + e.getMessage());
        }
    }

    private String queryDisplayName(Uri uri) {
        android.database.Cursor c = null;
        try {
            c = getContentResolver().query(uri,
                new String[] { android.provider.OpenableColumns.DISPLAY_NAME }, null, null, null);
            if (c != null && c.moveToFirst()) {
                int col = c.getColumnIndex(android.provider.OpenableColumns.DISPLAY_NAME);
                if (col >= 0) return c.getString(col);
            }
        } catch (Exception ignored) {
        } finally { if (c != null) c.close(); }
        String last = uri.getLastPathSegment();
        return last == null ? "imported_file" : last;
    }

    private String safeName(String input) {
        String name = new File(input).getName().replaceAll("[^A-Za-z0-9._ -]", "_").trim();
        while (name.startsWith(".")) name = name.substring(1);
        return name.isEmpty() ? "imported_file" : name;
    }

    private File[] files(String folder, String suffix) {
        File dir = new File(root, folder);
        File[] list = dir.listFiles((d, name) -> name.toLowerCase(java.util.Locale.ROOT).endsWith(suffix));
        if (list == null) return new File[0];
        Arrays.sort(list, Comparator.comparing(File::getName, String.CASE_INSENSITIVE_ORDER));
        return list;
    }

    private void chooseMod() {
        File[] mods = files("Mods", ".big");
        if (mods.length == 0) { toast("No imported .BIG mods yet"); return; }
        String[] labels = new String[mods.length];
        for (int i = 0; i < mods.length; i++) labels[i] = mods[i].getName();
        new AlertDialog.Builder(this).setTitle("Select active mod")
            .setItems(labels, (d, which) -> {
                String relative = "Mods/" + mods[which].getName();
                getSharedPreferences(SetupActivity.PREFS_NAME, MODE_PRIVATE).edit()
                    .putString(PREF_ACTIVE_MOD, relative).apply();
                toast("Active mod: " + mods[which].getName());
                refresh();
            }).setNegativeButton(android.R.string.cancel, null).show();
    }

    private void disableMod() {
        getSharedPreferences(SetupActivity.PREFS_NAME, MODE_PRIVATE).edit()
            .remove(PREF_ACTIVE_MOD).apply();
        toast("Mod disabled");
        refresh();
    }

    private void refresh() {
        if (status == null || root == null) return;
        String active = getSharedPreferences(SetupActivity.PREFS_NAME, MODE_PRIVATE)
            .getString(PREF_ACTIVE_MOD, null);
        File[] mods = files("Mods", ".big");
        File[] maps = files("Maps", ".map");
        StringBuilder b = new StringBuilder();
        b.append("Game content folder: ").append(root.getAbsolutePath());
        b.append("\n\nMods: ").append(mods.length);
        for (File f : mods) b.append("\n • ").append(f.getName());
        b.append("\n\nMaps: ").append(maps.length);
        for (File f : maps) b.append("\n • ").append(f.getName());
        b.append("\n\nActive mod: ").append(active == null ? "None" : active);
        b.append("\n\nOnly import files from a game copy you own. Map packages that require extra assets may need those files imported separately.");
        status.setText(b.toString());
    }

    private void toast(String message) {
        Toast.makeText(this, message, Toast.LENGTH_LONG).show();
    }
}
