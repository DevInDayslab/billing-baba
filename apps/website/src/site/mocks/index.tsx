import type { ComponentType } from 'react';
import type { Feature } from '../data';
import {
  BankScreen,
  DashboardScreen,
  GstScreen,
  InventoryScreen,
  InvoiceScreen,
  MobileDashboard,
  MobileInvoice,
  MobileParties,
  MobilePos,
  PartiesScreen,
  PosScreen,
  PricingScreen,
  ReportsScreen,
  SyncScreen,
  TeamScreen,
} from './Screens';

export const SCREENS: Record<Feature['mock'] | 'dashboard', ComponentType> = {
  dashboard: DashboardScreen,
  pos: PosScreen,
  invoice: InvoiceScreen,
  inventory: InventoryScreen,
  parties: PartiesScreen,
  gst: GstScreen,
  sync: SyncScreen,
  reports: ReportsScreen,
  pricing: PricingScreen,
  team: TeamScreen,
  bank: BankScreen,
  ai: DashboardScreen,
};

export const PHONE_SCREENS = {
  dashboard: MobileDashboard,
  invoice: MobileInvoice,
  parties: MobileParties,
  pos: MobilePos,
};

export { DesktopWindow, FloatChip, MonitorFrame, PhoneFrame, Scaled } from './Frames';
export { HeroDashboardScreen } from './HeroDashboard';
