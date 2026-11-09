import { useEffect, useState } from 'react';
import type { PlatformId } from '../data';

/** Best-effort OS detection for choosing the primary download. Defaults to Windows. */
export function detectPlatform(): PlatformId {
  if (typeof navigator === 'undefined') return 'windows';
  const ua = navigator.userAgent || '';
  if (/android/i.test(ua)) return 'android';
  if (/iPhone|iPad|iPod/i.test(ua)) return 'ios';
  // iPadOS 13+ reports as Mac with touch points
  if (/Macintosh/i.test(ua) && navigator.maxTouchPoints > 1) return 'ios';
  if (/Macintosh|Mac OS X/i.test(ua)) return 'macos';
  return 'windows';
}

export function usePlatform(): PlatformId {
  const [p, setP] = useState<PlatformId>('windows');
  useEffect(() => setP(detectPlatform()), []);
  return p;
}

export function useMediaQuery(query: string): boolean {
  const [m, setM] = useState(false);
  useEffect(() => {
    const mq = window.matchMedia(query);
    const on = () => setM(mq.matches);
    on();
    mq.addEventListener('change', on);
    return () => mq.removeEventListener('change', on);
  }, [query]);
  return m;
}
