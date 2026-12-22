package com.limelight.preferences;

import androidx.preference.Preference;
import androidx.preference.PreferenceGroup;
import androidx.preference.PreferenceScreen;
import androidx.recyclerview.widget.RecyclerView;

import com.limelight.R;

import java.util.ArrayList;
import java.util.HashMap;
import java.util.HashSet;
import java.util.List;
import java.util.Map;
import java.util.Set;

/**
 * Full-page navigation for the original Artemis preferences.
 *
 * Keep the native preference objects attached to their original screen: HDMI/
 * device capability checks, cross-page dependencies, dialogs, validation,
 * persistence and callbacks still run exactly as in Artemis.
 */
final class EchoSettingsNavigator {
    static final String HUB = EchoSettingsPages.HUB;
    private final StreamSettings activity;
    private final StreamSettings.SettingsFragment fragment;
    private final List<PreferenceGroup> groups = new ArrayList<>();
    private final Set<String> available = new HashSet<>();
    private final Map<String, Preference> links = new HashMap<>();
    private final Map<String, Preference> advancedLinks = new HashMap<>();

    EchoSettingsNavigator(StreamSettings activity, StreamSettings.SettingsFragment fragment,
                          PreferenceScreen screen) {
        this.activity = activity;
        this.fragment = fragment;
        // Collect before inserting navigation rows; original and device-filtered
        // preferences are never removed/reparented by this navigator.
        for (int i = 0; i < screen.getPreferenceCount(); i++) {
            Preference item = screen.getPreference(i);
            if (item instanceof PreferenceGroup) {
                PreferenceGroup group = (PreferenceGroup) item;
                group.setInitialExpandedChildrenCount(Integer.MAX_VALUE);
                groups.add(group);
                for (int k = 0; k < group.getPreferenceCount(); k++) {
                    Preference child = group.getPreference(k);
                    if (child.isVisible()) available.add(child.getKey());
                }
            }
        }
        int order = 1000;
        for (EchoSettingsPages.Page page : EchoSettingsPages.ALL) {
            if (!anyAvailable(page.basic) && !anyAvailable(page.advanced)) continue;
            Preference link = navRow(page.title, page.summary, order++, page.id);
            links.put(page.id, link);
            screen.addPreference(link);
            if (anyAvailable(page.advanced)) {
                Preference advanced = navRow("Advanced settings",
                    "More " + page.title.toLowerCase(java.util.Locale.ROOT) + " options",
                    2000 + order, page.id + "/advanced");
                advancedLinks.put(page.id, advanced);
                screen.addPreference(advanced);
            }
        }
    }

    private Preference navRow(String title, String summary, int order, String route) {
        Preference row = new Preference(fragment.requireContext());
        row.setKey("echo_navigation_" + route);
        row.setTitle(title);
        row.setSummary(summary);
        row.setPersistent(false);
        row.setOrder(order);
        row.setLayoutResource(R.layout.echo_settings_nav_row);
        row.setOnPreferenceClickListener(p -> {
            activity.showEchoPage(route);
            return true;
        });
        return row;
    }

    private boolean anyAvailable(String[] keys) {
        for (String key : keys) if (available.contains(key)) return true;
        return false;
    }

    static String title(String route) { return EchoSettingsPages.title(route); }

    static String subtitle(String route) { return EchoSettingsPages.subtitle(route); }

    static String parent(String route) { return EchoSettingsPages.parent(route); }

    void show(String route) {
        EchoSettingsPages.Page p = EchoSettingsPages.find(route);
        boolean advanced = route.endsWith("/advanced");
        Set<String> selected = new HashSet<>();
        if (p != null) {
            java.util.Collections.addAll(selected, advanced ? p.advanced : p.basic);
        }
        for (PreferenceGroup group : groups) {
            boolean visible = false;
            for (int i = 0; i < group.getPreferenceCount(); i++) {
                Preference child = group.getPreference(i);
                boolean show = available.contains(child.getKey()) && selected.contains(child.getKey());
                child.setVisible(show);
                visible |= show;
            }
            // Avoid a misleading "Advanced Settings" heading on a basic page.
            if ("category_advanced_settings".equals(group.getKey())) {
                group.setTitle("Stream engine");
            } else if ("category_video_settings".equals(group.getKey())) {
                group.setTitle(p != null && "performance".equals(p.id)
                    ? "Quality & latency" : "Display");
            }
            group.setVisible(visible);
        }
        for (Map.Entry<String, Preference> entry : links.entrySet()) {
            entry.getValue().setVisible(p == null);
        }
        for (Map.Entry<String, Preference> entry : advancedLinks.entrySet()) {
            entry.getValue().setVisible(p != null && !advanced && entry.getKey().equals(p.id));
        }
        // The screen's contents have entirely changed, not expanded inline.
        RecyclerView list = fragment.getListView();
        if (list != null) {
            list.post(() -> {
                list.scrollToPosition(0);
                list.setAlpha(0.65f);
                list.animate().alpha(1f).setDuration(140).start();
            });
        }
    }
}
