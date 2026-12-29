// edge-tts Sec-MS-GEC v2 token 算法（移植自 Python edge_tts/drm.py，2026-12 验证有效）
// ignore_for_file: constant_identifier_names

import 'dart:convert';
import 'dart:typed_data';

const int _M = 0xFFFFFFFF;
const int _WIN_EPOCH = 11644473600;
const String _TRUSTED_CLIENT_TOKEN = '6A5AA1D4EAFF4E9FB37E23D68491D6F4';

const List<int> _SHA256_INITIAL = [0x6A09E667, 0xBB67AE85, 0x3C6EF372, 0xA54FF53A, 0x510E527F, 0x9B05688C, 0x1F83D9AB, 0x5BE0CD19];
const List<int> _SHA256_STATE = [0xFD9FBEA2, 0x91243CE7, 0xBE499094, 0xCD2E1E0A, 0x6C006F49, 0x04BD35AB, 0xFEB0A7E4, 0x03EFFBD2];
const List<int> _SHA256_SCHEDULE = [0xEB24BF9E, 0x1558691F, 0xA0C09EE2, 0x0CFA32BA, 0xA622EE8C, 0xD1DD9491, 0xC0DD25A0, 0xF9E70AB6, 0xF0C31573, 0x7058CE4E, 0x7188E606, 0x00E5AB33, 0xD258B060, 0x72766564];
const List<int> _SHA256_ROUND_CONSTANTS = [0x428A2F98, 0x71374491, 0xB5C0FBCF, 0xE9B5DBA5, 0x3956C25B, 0x59F111F1, 0x923F82A4, 0xAB1C5ED5, 0xD807AA98, 0x12835B01, 0x243185BE, 0x550C7DC3, 0x72BE5D74, 0x80DEB1FE, 0x9BDC06A7, 0xC19BF174, 0xE49B69C1, 0xEFBE4786, 0x0FC19DC6, 0x240CA1CC, 0x2DE92C6F, 0x4A7484AA, 0x5CB0A9DC, 0x76F988DA, 0x983E5152, 0xA831C66D, 0xB00327C8, 0xBF597FC7, 0xC6E00BF3, 0xD5A79147, 0x06CA6351, 0x14292967, 0x27B70A85, 0x2E1B2138, 0x4D2C6DFC, 0x53380D13, 0x650A7354, 0x766A0ABB, 0x81C2C92E, 0x92722C85, 0xA2BFE8A1, 0xA81A664B, 0xC24B8B70, 0xC76C51A3, 0xD192E819, 0xD6990624, 0xF40E3585, 0x106AA070, 0x19A4C116, 0x1E376C08, 0x2748774C, 0x34B0BCB5, 0x391C0CB3, 0x4ED8AA4A, 0x5B9CCA4F, 0x682E6FF3, 0x748F82EE, 0x78A5636F, 0x84C87814, 0x8CC70208, 0x90BEFFFA, 0xA4506CEB, 0xBEF9A3F7, 0xC67178F2];
const List<int> _SHA256_BLOCK_CONSTANTS = [0x428A2F98, 0x71374491, 0xB5C0FBCF, 0xE9B5DBA5, 0x3956C25B, 0x59F111F1, 0x923F82A4, 0xAB1C5ED5, 0xD807AA98, 0x12835B01, 0x243185BE, 0x550C7DC3, 0x72BE5D74, 0x80DEB1FE, 0xC9DC06A7, 0xC19BF174, 0xE49B69C1, 0xEFBE4786, 0x0FC19DC6, 0x240CA1CC, 0x2DE92C6F, 0x4A7484AA, 0x5CB0A9DC, 0x76F988DA, 0x983E5152, 0xA831C66D, 0xB00327C8, 0xBF597FC7, 0xC6E00BF3, 0xD5A79147, 0x06CA6351, 0x14292967, 0x27B70A85, 0x2E1B2138, 0x4D2C6DFC, 0x53380D13, 0x650A7354, 0x766A0ABB, 0x81C2C92E, 0x92722C85, 0xA2BFE8A1, 0xA81A664B, 0xC24B8B70, 0xC76C51A3, 0xD192E819, 0xD6990624, 0xF40E3585, 0x106AA070, 0x19A4C116, 0x1E376C08, 0x2748774C, 0x34B0BCB5, 0x391C0CB3, 0x4ED8AA4A, 0x5B9CCA4F, 0x682E6FF3, 0x748F82EE, 0x78A5636F, 0x84C87814, 0x8CC70208, 0x90BEFFFA, 0xA4506CEB, 0xBEF9A3F7, 0xC67178F2];
const int _SHA256_ADJUSTMENT = 0xC9DC06A7;
const int _SHA256_SIGMA0_ADJUSTMENT = 0x059C0B80;
const int _SHA256_SIGMA1_ADJUSTMENT = 0x000B92C0;
const List<List<int>> _CS64_COEFFICIENTS = [[0xE82E91B1, 0xB32700D0], [0x44DE24C6, 0x88DFF51D], [0x3BEB65BC, 0x29514038], [0xC89C5933, 0xB328CBDF], [0x8D1EC211, 0xD405B4D5], [0x314EF5D5, 0x26E55F3C], [0xE92491B1, 0x607801C6], [0xF0A5B9D5, 0x82B2C1FB], [0x06064CF3, 0xFA51A3DA], [0xDA79FA60, 0x207CC464], [0xBED20560, 0x3C3C74F3], [0x89F9C9F8, 0xD2D14B61], [0x35FA38C6, 0xBB04A2C1], [0xCB49E3C6, 0xC5626167]];
const int _CS64_FACTOR = 0x82893933;
const int _CS64_ADJUSTMENT0 = 0xF2F90B1A;
const int _CS64_ADJUSTMENT1 = 0x0B1A0000;

int _rol16(int value) {
  value &= _M;
  return (((value << 16) & _M) | (value >>> 16)) & _M;
}

List<int> _wordsLe4Even(List<int> data) {
  final pad = (4 - data.length % 4) % 4;
  final bytes = <int>[...data, ...List<int>.filled(pad, 0)];
  if (bytes.isEmpty) return <int>[];
  final words = <int>[];
  for (int i = 0; i < bytes.length; i += 4) {
    words.add(bytes[i] | (bytes[i + 1] << 8) | (bytes[i + 2] << 16) | (bytes[i + 3] << 24));
  }
  if (words.length.isOdd) words.add(0);
  return words;
}

int _fromBytesBE(List<int> data, int start, int end) {
  int v = 0;
  for (int i = start; i < end; i++) {
    v = ((v << 8) | (data[i] & 0xFF)) & _M;
  }
  return v;
}

int _sigma0(int value) {
  value &= _M;
  return ((value >>> 7) ^ (value << 25) ^ (value >>> 18) ^ (value << 14) ^ (value >>> 3)) & _M;
}

int _sigma1(int value) {
  value &= _M;
  return ((value >>> 17) ^ (value << 15) ^ (value >>> 19) ^ (value << 13) ^ (value >>> 10)) & _M;
}

List<int> _sha256Rounds(List<int> state, List<int> words, [int firstRound = 0]) {
  int a = state[0], b = state[1], c = state[2], d = state[3];
  int e = state[4], f = state[5], g = state[6], h = state[7];
  const mask = _M;
  final constants = firstRound == 14 ? _SHA256_BLOCK_CONSTANTS : _SHA256_ROUND_CONSTANTS;
  int aligned = ((firstRound + 7) ~/ 8) * 8;
  if (aligned > 64) aligned = 64;
  for (int index = firstRound; index < aligned; index++) {
    final rotE = e * 0x100000001;
    final rotA = a * 0x100000001;
    final t1 = h + ((rotE >>> 6) ^ (rotE >>> 11) ^ (rotE >>> 25)) + (g ^ (e & (f ^ g))) + constants[index] + words[index];
    final t2 = ((rotA >>> 2) ^ (rotA >>> 13) ^ (rotA >>> 22)) + ((a & b) | (c & (a | b)));
    final na = (t1 + t2) & mask;
    final ne = (d + t1) & mask;
    h = g; g = f; f = e; e = ne; d = c; c = b; b = a; a = na;
  }
  for (int index = aligned; index < 64; index += 8) {
    var rotE = e * 0x100000001;
    var rotA = a * 0x100000001;
    var t1 = h + ((rotE >>> 6) ^ (rotE >>> 11) ^ (rotE >>> 25)) + (g ^ (e & (f ^ g))) + constants[index] + words[index];
    d = (d + t1) & mask;
    h = (t1 + ((rotA >>> 2) ^ (rotA >>> 13) ^ (rotA >>> 22)) + ((a & b) | (c & (a | b)))) & mask;
    rotE = d * 0x100000001;
    rotA = h * 0x100000001;
    t1 = g + ((rotE >>> 6) ^ (rotE >>> 11) ^ (rotE >>> 25)) + (f ^ (d & (e ^ f))) + constants[index + 1] + words[index + 1];
    c = (c + t1) & mask;
    g = (t1 + ((rotA >>> 2) ^ (rotA >>> 13) ^ (rotA >>> 22)) + ((h & a) | (b & (h | a)))) & mask;
    rotE = c * 0x100000001;
    rotA = g * 0x100000001;
    t1 = f + ((rotE >>> 6) ^ (rotE >>> 11) ^ (rotE >>> 25)) + (e ^ (c & (d ^ e))) + constants[index + 2] + words[index + 2];
    b = (b + t1) & mask;
    f = (t1 + ((rotA >>> 2) ^ (rotA >>> 13) ^ (rotA >>> 22)) + ((g & h) | (a & (g | h)))) & mask;
    rotE = b * 0x100000001;
    rotA = f * 0x100000001;
    t1 = e + ((rotE >>> 6) ^ (rotE >>> 11) ^ (rotE >>> 25)) + (d ^ (b & (c ^ d))) + constants[index + 3] + words[index + 3];
    a = (a + t1) & mask;
    e = (t1 + ((rotA >>> 2) ^ (rotA >>> 13) ^ (rotA >>> 22)) + ((f & g) | (h & (f | g)))) & mask;
    rotE = a * 0x100000001;
    rotA = e * 0x100000001;
    t1 = d + ((rotE >>> 6) ^ (rotE >>> 11) ^ (rotE >>> 25)) + (c ^ (a & (b ^ c))) + constants[index + 4] + words[index + 4];
    h = (h + t1) & mask;
    d = (t1 + ((rotA >>> 2) ^ (rotA >>> 13) ^ (rotA >>> 22)) + ((e & f) | (g & (e | f)))) & mask;
    rotE = h * 0x100000001;
    rotA = d * 0x100000001;
    t1 = c + ((rotE >>> 6) ^ (rotE >>> 11) ^ (rotE >>> 25)) + (b ^ (h & (a ^ b))) + constants[index + 5] + words[index + 5];
    g = (g + t1) & mask;
    c = (t1 + ((rotA >>> 2) ^ (rotA >>> 13) ^ (rotA >>> 22)) + ((d & e) | (f & (d | e)))) & mask;
    rotE = g * 0x100000001;
    rotA = c * 0x100000001;
    t1 = b + ((rotE >>> 6) ^ (rotE >>> 11) ^ (rotE >>> 25)) + (a ^ (g & (h ^ a))) + constants[index + 6] + words[index + 6];
    f = (f + t1) & mask;
    b = (t1 + ((rotA >>> 2) ^ (rotA >>> 13) ^ (rotA >>> 22)) + ((c & d) | (e & (c | d)))) & mask;
    rotE = f * 0x100000001;
    rotA = b * 0x100000001;
    t1 = a + ((rotE >>> 6) ^ (rotE >>> 11) ^ (rotE >>> 25)) + (h ^ (f & (g ^ h))) + constants[index + 7] + words[index + 7];
    e = (e + t1) & mask;
    a = (t1 + ((rotA >>> 2) ^ (rotA >>> 13) ^ (rotA >>> 22)) + ((b & c) | (d & (b | c)))) & mask;
  }
  return <int>[a, b, c, d, e, f, g, h];
}

void _expandSha256Schedule(List<int> words, [int firstWord = 16]) {
  for (int index = firstWord; index < 64; index++) {
    final x = words[index - 2], y = words[index - 15];
    final sigma1 = (x >>> 17) ^ (x << 15) ^ (x >>> 19) ^ (x << 13) ^ (x >>> 10);
    final sigma0 = (y >>> 7) ^ (y << 25) ^ (y >>> 18) ^ (y << 14) ^ (y >>> 3);
    words.add((sigma1 + words[index - 7] + sigma0 + words[index - 16]) & _M);
  }
}

List<int> _sha256Init(List<int> data) {
  final words = <int>[...List<int>.filled(14, 0)];
  words.add(_fromBytesBE(data, 0, 3));
  words.add(_fromBytesBE(data, 3, 7));
  for (int index = 16; index < 30; index++) {
    int value = _SHA256_SCHEDULE[index - 16];
    if (index - 2 >= 14) {
      value += index == 16 ? (_sigma1(words[index - 2]) ^ _SHA256_SIGMA1_ADJUSTMENT) : _sigma1(words[index - 2]);
    }
    if (index - 7 >= 14) value += words[index - 7];
    if (index - 15 >= 14) {
      value += index == 29 ? (_sigma0(words[index - 15]) ^ _SHA256_SIGMA0_ADJUSTMENT) : _sigma0(words[index - 15]);
    }
    words.add(value & _M);
  }
  words.add((_sigma1(words[28]) + words[23] + _sigma0(words[15]) + words[14] + _SHA256_ADJUSTMENT - _SHA256_ROUND_CONSTANTS[14]) & _M);
  _expandSha256Schedule(words, 31);
  final working = _sha256Rounds(_SHA256_STATE, words, 14);
  return <int>[for (int i = 0; i < 8; i++) (_SHA256_INITIAL[i] + working[i]) & _M];
}

Uint8List _sha256Digest(List<int> data) {
  final length = 57 + data.length;
  final padded = <int>[...data.sublist(7), 0x80];
  padded.addAll(List<int>.filled((55 - length) % 64, 0));
  final bitLen = length * 8;
  for (int i = 7; i >= 0; i--) {
    padded.add((bitLen >>> (i * 8)) & 0xFF);
  }
  var state = _sha256Init(data.sublist(0, 7));
  for (int offset = 0; offset < padded.length; offset += 64) {
    final words = <int>[for (int i = 0; i < 16; i++) _fromBytesBE(padded, offset + i * 4, offset + i * 4 + 4)];
    _expandSha256Schedule(words);
    final working = _sha256Rounds(state, words, 0);
    state = <int>[for (int i = 0; i < 8; i++) (state[i] + working[i]) & _M];
  }
  final out = Uint8List(32);
  for (int i = 0; i < 8; i++) {
    out[i * 4] = (state[i] >>> 24) & 0xFF;
    out[i * 4 + 1] = (state[i] >>> 16) & 0xFF;
    out[i * 4 + 2] = (state[i] >>> 8) & 0xFF;
    out[i * 4 + 3] = state[i] & 0xFF;
  }
  return out;
}

List<int> _cs64Digest(List<int> data, Uint8List digest) {
  int keyA = digest[0] | (digest[1] << 8) | (digest[2] << 16) | (digest[3] << 24);
  int keyB = digest[4] | (digest[5] << 8) | (digest[6] << 16) | (digest[7] << 24);
  keyA |= 1;
  keyB |= 1;
  final factors = <int>[(keyA * _CS64_FACTOR) & _M, (keyB * _CS64_FACTOR) & _M];
  final terms = <int>[];
  final offsets = <int>[];
  for (int index = 0; index < _CS64_COEFFICIENTS.length; index++) {
    terms.add((_CS64_COEFFICIENTS[index][0] * factors[index % 2]) & _M);
    offsets.add(_CS64_COEFFICIENTS[index][1]);
  }
  final words = _wordsLe4Even(<int>[0, ...data]);
  for (int index = 0; index < words.length; index++) {
    final word = words[index];
    int term = word * (index.isEven ? keyA : keyB);
    int offset = _rol16(word) * (index.isEven ? 0xEF0569FB : 0xC31713DB);
    if (index == 0) {
      term += _CS64_ADJUSTMENT0 * factors[0];
      offset += _CS64_ADJUSTMENT1;
    }
    terms.add(term & _M);
    offsets.add(offset & _M);
  }
  int swapAcc = 0, swapLast = 0, state = 0, acc = 0;
  for (int index = 0; index < terms.length; index += 2) {
    final x = terms[index], y = terms[index + 1];
    int t = _rol16((offsets[index] + x) & _M);
    int q = (t * 0x76F50F34) & _M;
    swapAcc += (_rol16(q) * 0xC3EFEA97 + q) & _M;
    t = _rol16((offsets[index + 1] + y) & _M);
    q = (t * 0x1881CE3C) & _M;
    swapLast = (_rol16(q) * 0x35BD1EC9 + q) & _M;
    swapAcc = (swapAcc + swapLast) & _M;
    state = (state * keyA + x) & _M;
    state = (_rol16(state) * 0xCF98B111) & _M;
    state = (_rol16(state) * 0x87085B9F) & _M;
    state = (_rol16(state) * 0x12CEB96D) & _M;
    state = (_rol16(state) * 0x257E1D83) & _M;
    acc += state;
    t = (state * keyB + y) & _M;
    t = (_rol16(t) * 0xA27416F5) & _M;
    t = (_rol16(t) * 0xD38396FF) & _M;
    state = (_rol16((_rol16(t) * 0x7C932B89) & _M) * 0xBFA49F69) & _M;
    acc = (acc + state) & _M;
  }
  return <int>[swapLast ^ state, swapAcc ^ acc];
}

String _hex(List<int> bytes) {
  final sb = StringBuffer();
  for (final b in bytes) {
    sb.write((b & 0xFF).toRadixString(16).padLeft(2, '0'));
  }
  return sb.toString().toUpperCase();
}

/// 计算 v2 token：`<16位hex>-<64位hex>`
String generateSecMsGecV2([int? unixTimestamp]) {
  int ticks = unixTimestamp ?? (DateTime.now().millisecondsSinceEpoch ~/ 1000);
  ticks += _WIN_EPOCH;
  ticks -= ticks % 300;
  final ticksNs = ticks * 10000000;
  final data = ascii.encode('$ticksNs$_TRUSTED_CLIENT_TOKEN');
  final digest = _sha256Digest(data);
  final cs = _cs64Digest(data, digest);
  final csBytes = <int>[];
  for (final w in cs) {
    csBytes.addAll(<int>[w & 0xFF, (w >>> 8) & 0xFF, (w >>> 16) & 0xFF, (w >>> 24) & 0xFF]);
  }
  return '${_hex(csBytes)}-${_hex(digest)}';
}
