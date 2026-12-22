import java.io.IOException;
import java.nio.ByteBuffer;
import java.nio.ByteOrder;
import java.util.Map;
import java.util.Set;
import java.util.TreeMap;
import java.util.TreeSet;
import java.util.regex.Pattern;
import java.util.zip.ZipFile;

/** Checks native-library parity, real ELF architecture and 16 KB LOAD alignment. */
class VerifyAabAbis {
    private static final Map<String, Integer> REQUIRED = Map.of("arm64-v8a", 183, "x86_64", 62);
    private static final Set<String> BASE = Set.of(
            "base/libapp.so", "base/libflutter.so", "base/libdartjni.so",
            "base/libdatastore_shared_counter.so", "base/librive_native.so");
    private static final Pattern LIB = Pattern.compile("([^/]+)/lib/([^/]+)/([^/]+[.]so)");
    private static final long PAGE = 16384;

    public static void main(String[] args) throws IOException {
        if (args.length != 1) throw new IllegalArgumentException("Expected one .aab path");
        Map<String, Set<String>> libraries = new TreeMap<>();
        REQUIRED.keySet().forEach(abi -> libraries.put(abi, new TreeSet<>()));
        try (var bundle = new ZipFile(args[0])) {
            for (var entries = bundle.entries(); entries.hasMoreElements();) {
                var entry = entries.nextElement();
                var match = LIB.matcher(entry.getName());
                if (!match.matches()) continue;
                String abi = match.group(2);
                var present = libraries.computeIfAbsent(abi, key -> new TreeSet<>());
                if (!present.add(match.group(1) + "/" + match.group(3))) {
                    throw new IOException("Duplicate entry: " + entry.getName());
                }
                if (REQUIRED.containsKey(abi)) {
                    try (var stream = bundle.getInputStream(entry)) {
                        verifyElf(entry.getName(), REQUIRED.get(abi), stream.readAllBytes());
                    }
                    System.out.println("ELF 16 KB OK  " + entry.getName());
                }
            }
        }
        for (var entry : libraries.entrySet()) {
            var required = REQUIRED.containsKey(entry.getKey())
                    ? BASE : Set.of("base/libapp.so", "base/libflutter.so");
            if (!entry.getValue().containsAll(required)) {
                var missing = new TreeSet<>(required);
                missing.removeAll(entry.getValue());
                throw new IOException(entry.getKey() + " missing required native libraries " + missing);
            }
        }
        for (String abi : REQUIRED.keySet()) {
            for (String otherAbi : REQUIRED.keySet()) {
                var missing = new TreeSet<>(libraries.get(otherAbi));
                missing.removeAll(libraries.get(abi));
                if (!missing.isEmpty()) throw new IOException(abi + " missing native peers " + missing);
            }
        }
        System.out.println("PASS: arm64-v8a and x86_64 each contain "
                + libraries.get("x86_64").size() + " verified libraries.");
    }

    private static void verifyElf(String name, int machine, byte[] bytes) throws IOException {
        var elf = ByteBuffer.wrap(bytes).order(ByteOrder.LITTLE_ENDIAN);
        if (bytes.length < 64 || elf.getInt(0) != 0x464c457f || bytes[4] != 2
                || bytes[5] != 1 || elf.getShort(16) != 3 || elf.getShort(18) != machine) {
            throw new IOException("Wrong ELF type or architecture: " + name);
        }
        long start = elf.getLong(32);
        int size = Short.toUnsignedInt(elf.getShort(54));
        int count = Short.toUnsignedInt(elf.getShort(56));
        if (start < 64 || size < 56 || count == 0 || start > bytes.length - (long) size * count) {
            throw new IOException("Invalid ELF program header table: " + name);
        }
        boolean hasLoad = false;
        for (int i = 0; i < count; i++) {
            int offset = (int) start + i * size;
            if (elf.getInt(offset) != 1) continue;
            hasLoad = true;
            long align = elf.getLong(offset + 48);
            long fileOffset = elf.getLong(offset + 8);
            long virtualAddress = elf.getLong(offset + 16);
            if (align < PAGE || (align & (align - 1)) != 0
                    || (fileOffset & (PAGE - 1)) != (virtualAddress & (PAGE - 1))) {
                throw new IOException("Incompatible PT_LOAD alignment: " + name);
            }
        }
        if (!hasLoad) throw new IOException("No PT_LOAD segments: " + name);
    }
}
