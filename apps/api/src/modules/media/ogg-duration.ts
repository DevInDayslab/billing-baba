/**
 * Length of an Ogg/Opus voice note in seconds (WhatsApp's format), read from the
 * last page's granule position. Returns null when it cannot be determined.
 */
export function oggOpusSeconds(bytes: Uint8Array): number | null {
  const view = new DataView(bytes.buffer, bytes.byteOffset, bytes.byteLength);
  const isPage = (i: number) =>
    bytes[i] === 0x4f &&
    bytes[i + 1] === 0x67 &&
    bytes[i + 2] === 0x67 &&
    bytes[i + 3] === 0x53;
  if (bytes.byteLength < 27 || !isPage(0)) return null;
  for (let i = bytes.byteLength - 27; i >= 0; i--) {
    if (!isPage(i)) continue;
    const granule = view.getBigUint64(i + 6, true);
    if (granule === 0xffffffffffffffffn || granule < 0n) return null;
    return Number(granule) / 48000;
  }
  return null;
}
