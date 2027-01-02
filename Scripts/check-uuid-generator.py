"""Exercise the bundled helper over its actual framed protocol."""
import json
import struct
import subprocess
import sys
import uuid

NS = "6ba7b810-9dad-11d1-80b4-00c04fd430c8"
SAMPLE = "0195b514-74a3-7250-b9bb-70e07500ed8b"


def run(command, args=None, *, uppercase=False, namespace=NS, base32=False, error=None):
    data = json.dumps(dict(command=command, arguments=args or {}, uppercase=uppercase,
                           namespace=namespace, base32=base32)).encode()
    frame = subprocess.check_output([sys.argv[1]], input=struct.pack("<I", len(data)) + data, timeout=15)
    assert struct.unpack("<I", frame[:4])[0] == len(frame) - 4
    reply = json.loads(frame[4:])
    assert reply.get("failure") == error, (command, reply.get("failure"), error)
    if error:
        assert not reply["values"]
    return reply["values"]


assert run("generateV5", {"name": "www.example.com"}) == ["2ed6657d-e927-568b-95e1-2665a8aea6a2"]
assert run("generateV5", {"name": "測試", "numberOfUUIDsToGenerate": "2"}, uppercase=True) == [
    str(uuid.uuid5(uuid.UUID(NS), "測試")).upper()] * 2
run("generateV5", {"name": "a"}, namespace="", error="namespace")
run("generateV5", error="name")
for command, version in [("generate", 4), ("generateV7", 7)]:
    values = run(command, {"numberOfUUIDsToGenerate": "10"})
    assert len(set(values)) == 10 and all(uuid.UUID(v).version == version for v in values)
    for bad in ("0", "2abc", "-1", "1.5", "10001"):
        run(command, {"numberOfUUIDsToGenerate": bad}, error="count")
assert len(run("generate", {"numberOfUUIDsToGenerate": "  "})) == 1
ulids = run("generateUlid", {"numberOfULIDsToGenerate": "10000"})
assert len(set(ulids)) == 10000 and ulids == sorted(ulids) and all(len(v) == 26 for v in ulids)
assert run("formatUuid", {"uuid": SAMPLE.replace("-", "").upper()}) == [SAMPLE.upper()]
run("formatUuid", {"uuid": "123"}, error="uuid")
packed = run("packTypeID", {"suffix": "doctor", "uuid": SAMPLE})[0]
assert packed == "doctor_01jpth8x53e98bkevgw1tg1vcb", packed
for value in (packed, packed.upper()):
    assert run("parseTypeID", {"typeID": value}) == [SAMPLE]
for value in run("generateTypeID", {"prefix": "test_id"}) + run("generateV7", base32=True):
    assert uuid.UUID(run("parseTypeID", {"typeID": value})[0]).version == 7
run("generateTypeID", {"prefix": "bad1"}, error="prefix")
run("packTypeID", {"suffix": "doctor", "uuid": "bad"}, error="uuid")
run("parseTypeID", {"typeID": "bad_8" + "0" * 25}, error="typeID")
assert run("viewHistory") == []
run("unknown", error="unknown")
for bad in ("aaaaaaaa-aaaa-0aaa-8aaa-aaaaaaaaaaaa", "aaaaaaaa-aaaa-4aaa-0aaa-aaaaaaaaaaaa"):
    run("generateV5", {"name": "x"}, namespace=bad, error="namespace")
    run("packTypeID", {"suffix": "doctor", "uuid": bad}, error="uuid")
for prefix in ("_a", "a_", "a" * 64, "A"):
    run("generateTypeID", {"prefix": prefix}, error="prefix")
run("generateUlid", {"numberOfULIDsToGenerate": "2abc"}, error="count")
run("generateTypeID", {"prefix": "a", "numberOfUUIDsToGenerate": "0"}, error="count")
assert run("packTypeID", {"suffix": "doctor", "uuid": SAMPLE}, uppercase=True) == [packed.upper()]
for mark in ("\u200c", "\u200d", "\ufe0f", "\u0301", "１"):
    assert run("formatUuid", {"uuid": SAMPLE[:8] + mark + SAMPLE[8:]}) == [SAMPLE]
for cmd in ("generateV7", "generateTypeID"):
    values = run(cmd, {"prefix": "test", "numberOfUUIDsToGenerate": "10000"})
    assert len(set(values)) == 10000 and values == sorted(values), cmd
print("UUIDGenerator: 9 commands passed")
