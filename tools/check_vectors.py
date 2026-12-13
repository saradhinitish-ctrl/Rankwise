#!/usr/bin/env python3
"""Independent check of shared/vectors/*.json using Python's `cryptography` library (not the Dart code path).
If this passes, the vectors follow the standard algorithms (Ed25519, X25519, HKDF-SHA256, HMAC-SHA256, ChaCha20-Poly1305,
Argon2id, BIP-39), so any other implementation of the spec can be tested against the same files."""
import hashlib, json, pathlib, re, struct, sys, zlib
from cryptography.hazmat.primitives import hashes, hmac as chmac
from cryptography.hazmat.primitives.asymmetric.ed25519 import Ed25519PrivateKey, Ed25519PublicKey
from cryptography.hazmat.primitives.asymmetric.x25519 import X25519PrivateKey, X25519PublicKey
from cryptography.hazmat.primitives.ciphers.aead import ChaCha20Poly1305
from cryptography.hazmat.primitives.kdf.hkdf import HKDF
from cryptography.hazmat.primitives.kdf.argon2 import Argon2id
from cryptography.hazmat.primitives.serialization import Encoding, PublicFormat

ROOT = pathlib.Path(__file__).resolve().parent.parent
V = lambda n: json.loads((ROOT / f'shared/vectors/{n}.json').read_text())
H = bytes.fromhex
be32 = lambda n: struct.pack('>I', n); be64 = lambda n: struct.pack('>Q', n)
lp = lambda fields: b''.join(be32(len(f)) + f for f in fields)
def unlp(d):
    out, i = [], 0
    while i < len(d):
        n = struct.unpack('>I', d[i:i+4])[0]; i += 4; out.append(d[i:i+n]); i += n
    return out
def hkdf(ikm, info, length=32): return HKDF(hashes.SHA256(), length, None, info).derive(ikm)
def hmac(k, d):
    h = chmac.HMAC(k, hashes.SHA256()); h.update(d); return h.finalize()
def edpub(seed): return Ed25519PrivateKey.from_private_bytes(seed).public_key().public_bytes(Encoding.Raw, PublicFormat.Raw)
def xpub(seed): return X25519PrivateKey.from_private_bytes(seed).public_key().public_bytes(Encoding.Raw, PublicFormat.Raw)
fails = []
def check(name, cond):
    print(('ok   ' if cond else 'FAIL ') + name)
    if not cond: fails.append(name)

# BIP-39 + root
words = (ROOT / 'shared/vectors/bip39_english.txt').read_text().split()
def to_words(ent):
    bits = bin(int.from_bytes(ent, 'big'))[2:].zfill(128) + bin(hashlib.sha256(ent).digest()[0])[2:].zfill(8)[:4]
    return [words[int(bits[i*11:i*11+11], 2)] for i in range(12)]
v = V('phrase_root')
for who in 'ab':
    ent = H(v[who]['entropy']); check(f'bip39 words ({who})', to_words(ent) == v[who]['words'])
    seed = hkdf(ent, b'rankwise-root-v1')
    check(f'root public ({who})', edpub(seed).hex() == v[who]['rootPublic'])
    check(f'root id ({who})', hashlib.sha256(H(v[who]['rootPublic'])).hexdigest() == v[who]['rootId'])
check('bip39 reference vector (all-zero entropy)', to_words(bytes(16))[:2] == ['abandon', 'abandon'] and to_words(bytes(16))[-1] == 'about')

# device certificate
c = V('device_cert'); seed = H(c['deviceSeed'])
check('device signing public', edpub(seed[:32]).hex() == c['signPublic'])
check('device agreement public', xpub(seed[32:]).hex() == c['agreePublic'])
outer = unlp(H(c['certificate'])); body = unlp(outer[0])
check('cert body fields', [body[0], body[1], body[2]] == [c['deviceId'].encode(), c['person'].encode(), c['platform'].encode()])
rootseed = hkdf(H(V('phrase_root')['a']['entropy']), b'rankwise-root-v1')
sig = Ed25519PrivateKey.from_private_bytes(rootseed).sign(b'rankwise-cert-v1' + outer[0])
check('cert signature (Ed25519 is deterministic)', sig.hex() == c['signature'])
Ed25519PublicKey.from_public_bytes(H(c['rootPublic'])).verify(sig, b'rankwise-cert-v1' + outer[0]); check('cert verifies', True)

# pair root, re-key, chain
p = V('pair_root'); d2 = H(V('device_cert')['deviceSeed'])
dev2seed = bytes(((i * 7 + 4 * 31 + (i >> 8)) & 0xff) for i in range(64))
shared = X25519PrivateKey.from_private_bytes(seed[32:]).exchange(X25519PublicKey.from_public_bytes(xpub(dev2seed[32:])))
check('static shared secret', shared.hex() == p['staticShared'])
root0 = hkdf(shared, lp([b'rankwise-pair-v1', p['pid'].encode(), p['sender'].encode(), p['recipient'].encode()]))
check('pair root', root0.hex() == p['root'])
r = V('day_rekey')
ds = X25519PrivateKey.from_private_bytes(H(r['daySeedA'])).exchange(X25519PublicKey.from_public_bytes(xpub(H(r['daySeedB']))))
check('day shared', ds.hex() == r['dayShared'])
root1 = hkdf(root0 + ds, b'rankwise-day-rekey-v1' + be64(r['day']))
check('day re-key', root1.hex() == r['newRoot'])
ch = V('chain'); chain = hkdf(H(ch['root']), b'rankwise-chain-v1'); got = []
for _ in range(5): got.append(hmac(chain, b'\x01').hex()); chain = hmac(chain, b'\x02')
check('chain message keys', got == ch['messageKeys'])

# bundle
b = V('bundle'); env = H(b['envelope']); mk = H(b['messageKey'])
key = hkdf(mk, b'rankwise-bundle-key'); nonce = hkdf(mk, b'rankwise-bundle-nonce', 12)
aad = lp([b['pid'].encode(), b['sender'].encode(), b['recipient'].encode(), be64(b['seq'])])
check('bundle header', env[0] == 1 and struct.unpack('>Q', env[1:9])[0] == b['seq'])
padded = ChaCha20Poly1305(key).decrypt(nonce, env[9:], aad)
check('bundle padded to 64', len(padded) % 64 == 0)
n = struct.unpack('>I', padded[:4])[0]
check('bundle records', zlib.decompress(padded[4:4+n]).hex() == b['records'])

# media
m = V('media'); mk2 = H(m['key']); plain = b''
for i, ct in enumerate(m['chunks']):
    plain += ChaCha20Poly1305(mk2).decrypt(bytes(4) + be64(i), H(ct), lp([m['blobId'].encode(), be64(i), be64(len(m['chunks']))]))
check('media chunks decrypt', hashlib.sha256(plain).hexdigest() == m['plaintextSha256'] and len(plain) == m['plaintextLength'])

# safety code
s = V('safety'); src = (ROOT / 'app/lib/crypto/safety.dart').read_text()
emoji = re.findall(r"'([^']+)'", src[src.index('const _emoji'):src.index('];')])
pubs = sorted([H(s['rootA']), H(s['rootB'])]); d = hkdf(b''.join(pubs), b'rankwise-safety-v1')
check('safety emojis', [emoji[d[i] & 63] for i in range(4)] == s['emojis'])
check('safety digits', str(int.from_bytes(d[4:12], 'big') % 10**12).zfill(12) == s['digits'])

# pin vault
pv = V('pin_vault')
stretched = Argon2id(salt=H(pv['salt']), length=32, iterations=pv['iterations'], lanes=1, memory_cost=pv['memoryKiB']).derive(pv['pin'].encode())
wk = hkdf(stretched + H(pv['deviceKey']), b'rankwise-wrap-v1')
f = unlp(H(pv['blob']))
check('pin vault unwrap', ChaCha20Poly1305(wk).decrypt(f[1], f[2], b'rankwise-dbkey').hex() == pv['databaseKey'])

sys.exit(1 if fails else 0)
