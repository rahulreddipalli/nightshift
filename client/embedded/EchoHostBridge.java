package com.nightshift.gaming;

import android.app.Activity;
import android.content.ComponentName;
import android.content.Context;
import android.content.Intent;
import android.content.ServiceConnection;
import android.os.Handler;
import android.os.IBinder;
import android.os.Looper;

import com.limelight.binding.PlatformBinding;
import com.limelight.computers.ComputerManagerService;
import com.limelight.nvstream.http.ComputerDetails;
import com.limelight.nvstream.http.NvApp;
import com.limelight.nvstream.http.NvHTTP;
import com.limelight.nvstream.http.PairingManager;
import com.limelight.nvstream.wol.WakeOnLanSender;
import com.limelight.utils.ServerHelper;

import java.io.IOException;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;

import io.flutter.plugin.common.MethodCall;
import io.flutter.plugin.common.MethodChannel;

/** A UI-free adapter around Artemis's existing discovery, database and pairing service. */
final class EchoHostBridge {
    private final Activity activity;
    private final Handler main = new Handler(Looper.getMainLooper());
    private final ExecutorService work = Executors.newSingleThreadExecutor();
    private volatile ComputerManagerService.ComputerManagerBinder binder;
    private volatile boolean ready, destroyed;
    private boolean bound, requested, foreground, polling, pairing;
    private volatile boolean pairCancelled;
    private volatile NvHTTP pairingHttp;
    private String discoveryError;
    private Thread readiness;

    EchoHostBridge(Activity activity) { this.activity = activity; }

    private final ServiceConnection connection = new ServiceConnection() {
        @Override public void onServiceConnected(ComponentName name, IBinder service) {
            final ComputerManagerService.ComputerManagerBinder local =
                (ComputerManagerService.ComputerManagerBinder) service;
            binder = local;
            readiness = new Thread(() -> {
                local.waitForReady();
                if (Thread.currentThread().isInterrupted()) return;
                main.post(() -> {
                    if (!destroyed && binder == local) {
                        ready = true;
                        startIfNeeded();
                    }
                });
            }, "Echo discovery readiness");
            readiness.start();
        }
        @Override public void onServiceDisconnected(ComponentName name) {
            ready = false;
            polling = false;
            binder = null;
        }
    };

    private void ensureBound() {
        if (!bound && !destroyed) {
            bound = activity.bindService(new Intent(activity, ComputerManagerService.class),
                connection, Context.BIND_AUTO_CREATE);
            if (!bound) discoveryError = "Could not connect to the discovery service.";
        }
    }

    private void startIfNeeded() {
        if (ready && binder != null && requested && foreground && !polling && !pairing && !destroyed) {
            try {
                binder.startPolling(details -> { /* Snapshots are read from the service database. */ });
                polling = true;
                discoveryError = null;
            } catch (RuntimeException ex) {
                polling = false;
                discoveryError = "LAN discovery unavailable. Check your network permissions.";
            }
        }
    }

    private void stopPolling() {
        if (polling && binder != null) binder.stopPolling();
        polling = false;
    }

    void resume() { foreground = true; startIfNeeded(); }
    void pause() { foreground = false; stopPolling(); }
    void releaseForStream() {
        // ShortcutTrampoline owns its own service binding and polling listener.
        // Drop Echo's binding so its normal unbind cleanup can run.
        requested = false;
        foreground = false;
        stopPolling();
        if (readiness != null) readiness.interrupt();
        ready = false;
        binder = null;
        if (bound) { activity.unbindService(connection); bound = false; }
    }
    void close() {
        destroyed = true;
        cancelPair();
        stopPolling();
        if (readiness != null) readiness.interrupt();
        work.shutdownNow();
        if (bound) { activity.unbindService(connection); bound = false; }
        binder = null;
    }

    private void discover() {
        requested = true;
        ensureBound();
        startIfNeeded();
    }

    private Map<String,Object> hostMap(ComputerDetails pc) {
        Map<String,Object> row = new HashMap<>();
        row.put("uuid", pc.uuid);
        row.put("name", pc.name == null ? "Unknown PC" : pc.name);
        ComputerDetails.AddressTuple addr = pc.activeAddress != null ? pc.activeAddress :
            pc.localAddress != null ? pc.localAddress : pc.manualAddress;
        row.put("address", addr == null ? "" : addr.address);
        row.put("state", pc.state.name().toLowerCase(java.util.Locale.ROOT));
        // A pinned server certificate is the durable trust relationship, including when offline.
        row.put("saved", pc.serverCert != null);
        row.put("paired", pc.serverCert != null && pc.pairState == PairingManager.PairState.PAIRED);
        row.put("canWake", pc.macAddress != null && !pc.macAddress.isEmpty());
        return row;
    }

    private Map<String,Object> snapshot() {
        Map<String,Object> result = new HashMap<>();
        List<Map<String,Object>> hosts = new ArrayList<>();
        ComputerManagerService.ComputerManagerBinder local = binder;
        if (ready && local != null) {
            for (ComputerDetails pc : local.echoSnapshotComputers()) {
                if (pc.uuid != null && !pc.uuid.isEmpty()) hosts.add(hostMap(pc));
            }
        }
        result.put("hosts", hosts);
        result.put("ready", ready);
        result.put("scanning", polling);
        result.put("error", discoveryError);
        return result;
    }

    private interface Task { Object run() throws Exception; }
    private void async(MethodChannel.Result result, Task task) {
        work.execute(() -> {
            try {
                Object value = task.run();
                main.post(() -> { if (!destroyed) result.success(value); });
            } catch (Exception e) {
                main.post(() -> { if (!destroyed) result.error("origin", safeMessage(e), null); });
            }
        });
    }
    private String safeMessage(Exception e) {
        if (e instanceof IllegalStateException) return e.getMessage();
        return "Could not contact the PC. Check its network and pairing.";
    }

    private ComputerManagerService.ComputerManagerBinder waitBinder() throws Exception {
        long until = android.os.SystemClock.elapsedRealtime() + 10000;
        while ((!ready || binder == null) && !destroyed &&
               android.os.SystemClock.elapsedRealtime() < until) Thread.sleep(100);
        if (!ready || binder == null || destroyed) throw new IllegalStateException("Discovery is not ready.");
        return binder;
    }

    private ComputerDetails awaitComputer(ComputerManagerService.ComputerManagerBinder local, String uuid, boolean online) throws Exception {
        long until = android.os.SystemClock.elapsedRealtime() + 10000;
        do {
            ComputerDetails pc = local.getComputer(uuid);
            if (pc != null && (!online || (pc.state == ComputerDetails.State.ONLINE && pc.activeAddress != null))) {
                return new ComputerDetails(pc);
            }
            Thread.sleep(200);
        } while (!destroyed && android.os.SystemClock.elapsedRealtime() < until);
        throw new IllegalStateException(online ? "PC is offline or still waking." : "PC is no longer saved.");
    }

    private NvHTTP http(ComputerManagerService.ComputerManagerBinder local, ComputerDetails pc) throws IOException {
        return new NvHTTP(ServerHelper.getCurrentAddressFromComputer(pc), pc.httpsPort,
            local.getUniqueId(), pc.serverCert, PlatformBinding.getCryptoProvider(activity));
    }

    private Map<String,Object> library(String uuid) throws Exception {
        ComputerManagerService.ComputerManagerBinder local = waitBinder();
        ComputerDetails pc = awaitComputer(local, uuid, true);
        if (pc.serverCert == null || pc.pairState != PairingManager.PairState.PAIRED)
            throw new IllegalStateException("Pair this PC before loading its library.");
        NvHTTP conn = http(local, pc);
        conn.requireEchoPinnedCertificate();
        List<Map<String,Object>> games = new ArrayList<>();
        for (NvApp app : conn.getAppList()) {
            if (app.getAppName() == null || app.getAppName().isEmpty() || app.getAppId() <= 0) continue;
            String appUuid = app.getAppUUID();
            Map<String,Object> game = new HashMap<>();
            game.put("id", pc.uuid + ":" + (appUuid == null || appUuid.isEmpty() ? app.getAppId() : appUuid));
            game.put("name", app.getAppName());
            game.put("app_uuid", appUuid == null || appUuid.isEmpty() ? null : appUuid);
            game.put("app_id", app.getAppId());
            game.put("hdr", app.isHdrSupported());
            games.add(game);
        }
        Map<String,Object> result = new HashMap<>();
        result.put("version", 1);
        result.put("host_uuid", pc.uuid);
        result.put("host_name", pc.name == null ? "Origin" : pc.name);
        result.put("host_address", pc.activeAddress.address);
        result.put("games", games);
        return result;
    }

    private void cancelPair() {
        pairCancelled = true;
        NvHTTP conn = pairingHttp;
        if (conn != null) conn.cancelEchoRequests();
    }

    private void pair(String uuid, String pin, MethodChannel.Result result) {
        if (pairing) { result.error("pair", "A pairing request is already running.", null); return; }
        if (pin == null || !pin.matches("[0-9]{4}")) {
            result.error("pair", "Invalid PIN.", null); return;
        }
        if (!ready || binder == null) { result.error("pair", "Discovery is not ready.", null); return; }
        ComputerManagerService.ComputerManagerBinder local = binder;
        ComputerDetails live = local.getComputer(uuid);
        if (live == null || live.state != ComputerDetails.State.ONLINE || live.activeAddress == null) {
            result.error("pair", "PC must be online to pair.", null); return;
        }
        final ComputerDetails pc = new ComputerDetails(live);
        pairing = true;
        pairCancelled = false;
        stopPolling();
        work.execute(() -> {
            String failure = null;
            Map<String,Object> host = null;
            try {
                local.waitForPollingStopped();
                if (pairCancelled) throw new IllegalStateException("Pairing cancelled.");
                NvHTTP conn = http(local, pc);
                pairingHttp = conn;
                if (pairCancelled) throw new IllegalStateException("Pairing cancelled.");
                conn.limitEchoPairingWait();
                if (!(pc.serverCert != null && conn.getPairState() == PairingManager.PairState.PAIRED)) {
                    PairingManager pm = conn.getPairingManager();
                    String serverInfo = conn.getServerInfo(true);
                    if (pairCancelled) throw new IllegalStateException("Pairing cancelled.");
                    PairingManager.PairState state = pm.pair(serverInfo, pin, null);
                    if (state != PairingManager.PairState.PAIRED || pm.getPairedCert() == null)
                        throw new IllegalStateException(state == PairingManager.PairState.PIN_WRONG ?
                            "Incorrect PIN. Try again." : "Pairing was not accepted by the PC.");
                    if (pairCancelled) throw new IllegalStateException("Pairing cancelled.");
                    local.echoSavePairing(pc.uuid, pm.getPairedCert());
                }
                host = hostMap(local.getComputer(uuid));
            } catch (Exception e) { failure = pairCancelled ? "Pairing cancelled." : safeMessage(e); }
            finally { pairingHttp = null; }
            final String error = failure;
            final Map<String,Object> value = host;
            main.post(() -> {
                pairing = false;
                if (destroyed) return;
                startIfNeeded();
                if (error == null) result.success(value);
                else result.error("pair", error, null);
            });
        });
    }

    boolean handle(MethodCall call, MethodChannel.Result result) {
        String uuid = call.argument("uuid");
        switch (call.method) {
            case "originStart": discover(); result.success(null); return true;
            case "originStop": requested = false; stopPolling(); result.success(null); return true;
            case "originSnapshot": result.success(snapshot()); return true;
            case "originPin": result.success(PairingManager.generatePinString()); return true;
            case "originPair": pair(uuid, call.argument("pin"), result); return true;
            case "originCancelPair": cancelPair(); result.success(null); return true;
            case "originAdd":
                discover();
                String address = call.argument("address");
                Integer port = call.argument("port");
                if (address == null || address.trim().isEmpty() || port == null || port < 1 || port > 65535) {
                    result.error("origin", "Invalid PC address.", null); return true;
                }
                async(result, () -> {
                    ComputerManagerService.ComputerManagerBinder local = waitBinder();
                    ComputerDetails candidate = new ComputerDetails();
                    candidate.manualAddress = new ComputerDetails.AddressTuple(address, port);
                    if (!local.addComputerBlocking(candidate)) throw new IllegalStateException("PC not found at that address.");
                    return hostMap(candidate);
                });
                return true;
            case "originLibrary": discover(); async(result, () -> library(uuid)); return true;
            case "originWake":
                discover();
                async(result, () -> {
                    ComputerDetails pc = awaitComputer(waitBinder(), uuid, false);
                    if (pc.serverCert == null) throw new IllegalStateException("Pair this PC before waking it.");
                    WakeOnLanSender.sendWolPacket(pc);
                    return null;
                });
                return true;
            case "originForget":
                async(result, () -> {
                    ComputerManagerService.ComputerManagerBinder local = waitBinder();
                    ComputerDetails pc = awaitComputer(local, uuid, false);
                    local.removeComputer(pc);
                    return null;
                });
                return true;
            default: return false;
        }
    }
}
