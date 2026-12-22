"""Expose narrow native service methods for the Echo host directory."""
from pathlib import Path
import shutil

DIR = Path(__file__).resolve().parent

def once(text, before, after):
    if text.count(before) != 1:
        raise ValueError(f"Expected pinned host engine anchor {before!r}")
    return text.replace(before, after, 1)

def patch_hosts(artemis: Path) -> None:
    java = artemis / "app/src/main/java"
    service = java / "com/limelight/computers/ComputerManagerService.java"
    s = service.read_text()
    s = once(s, "        public ComputerDetails getComputer(String uuid) {", """        // Echo reads copies of the same database-backed native host records.
        public java.util.List<ComputerDetails> echoSnapshotComputers() {
            java.util.List<ComputerDetails> result = new java.util.ArrayList<>();
            synchronized (pollingTuples) {
                for (PollingTuple tuple : pollingTuples) {
                    result.add(new ComputerDetails(tuple.computer));
                }
            }
            return result;
        }

        // Persist the certificate immediately after the original cryptographic
        // pairing handshake, rather than relying on the next periodic poll.
        public void echoSavePairing(String uuid, java.security.cert.X509Certificate cert) {
            if (cert == null) throw new IllegalArgumentException("Missing paired certificate");
            synchronized (pollingTuples) {
                for (PollingTuple tuple : pollingTuples) {
                    if (!uuid.equals(tuple.computer.uuid)) continue;
                    synchronized (tuple.networkLock) {
                        if (!getLocalDatabaseReference()) throw new IllegalStateException("Host database unavailable");
                        try {
                            tuple.computer.serverCert = cert;
                            tuple.computer.pairState = PairingManager.PairState.PAIRED;
                            dbManager.updateComputer(tuple.computer);
                            return;
                        } finally {
                            releaseLocalDatabaseReference();
                        }
                    }
                }
            }
            throw new IllegalStateException("PC no longer saved");
        }

        public ComputerDetails getComputer(String uuid) {""")
    service.write_text(s)
    http = java / "com/limelight/nvstream/http/NvHTTP.java"
    s = http.read_text()
    s = once(s, "    private X509Certificate serverCert;", """    private X509Certificate serverCert;
    private boolean echoRequirePairedCertificate;

    public void requireEchoPinnedCertificate() {
        if (serverCert == null) throw new IllegalStateException("No pinned PC certificate");
        echoRequirePairedCertificate = true;
    }""")
    s = once(s, "            public void checkServerTrusted(X509Certificate[] certs, String authType) throws CertificateException {", """            public void checkServerTrusted(X509Certificate[] certs, String authType) throws CertificateException {
                if (echoRequirePairedCertificate) {
                    if (certs.length == 0 || serverCert == null || !certs[0].equals(serverCert))
                        throw new CertificateException("Echo paired certificate mismatch");
                    return;
                }""")
    s = once(s, "    void setServerCert(X509Certificate serverCert) {", """    // Only Echo's explicit pairing operation opts into a bounded PIN wait.
    public void limitEchoPairingWait() {
        httpClientLongConnectNoReadTimeout = httpClientLongConnectNoReadTimeout.newBuilder()
                .callTimeout(180, TimeUnit.SECONDS).build();
    }

    public void cancelEchoRequests() {
        httpClientLongConnectTimeout.dispatcher().cancelAll();
        httpClientLongConnectNoReadTimeout.dispatcher().cancelAll();
        httpClientShortConnectTimeout.dispatcher().cancelAll();
    }

    void setServerCert(X509Certificate serverCert) {""")
    http.write_text(s)
    shutil.copyfile(DIR / "EchoHostBridge.java", java / "com/nightshift/gaming/EchoHostBridge.java")
