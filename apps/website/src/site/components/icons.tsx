import {
  AndroidLogo,
  AppleLogo,
  Bank,
  CashRegister,
  ChartLineUp,
  FileText,
  Package,
  Receipt,
  Sparkle,
  Tag,
  UsersFour,
  UsersThree,
  WifiSlash,
  WindowsLogo,
} from '@phosphor-icons/react';
import type { IconProps } from '@phosphor-icons/react';
import type { ComponentType } from 'react';
import type { PlatformId } from '../data';

export const FEATURE_ICONS: Record<string, ComponentType<IconProps>> = {
  'cash-register': CashRegister,
  receipt: Receipt,
  boxes: Package,
  users: UsersThree,
  'file-text': FileText,
  'wifi-off': WifiSlash,
  chart: ChartLineUp,
  tag: Tag,
  team: UsersFour,
  sparkle: Sparkle,
  bank: Bank,
};

export const PLATFORM_ICONS: Record<PlatformId, ComponentType<IconProps>> = {
  windows: WindowsLogo,
  macos: AppleLogo,
  android: AndroidLogo,
  ios: AppleLogo,
};

export function FeatureIcon({ name, ...rest }: { name: string } & IconProps) {
  const Icon = FEATURE_ICONS[name] ?? Receipt;
  return <Icon weight="duotone" {...rest} />;
}

export function PlatformIcon({ id, ...rest }: { id: PlatformId } & IconProps) {
  const Icon = PLATFORM_ICONS[id];
  return <Icon weight="fill" {...rest} />;
}
