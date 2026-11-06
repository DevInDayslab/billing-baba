export type MarketingNavItem = {
  label: string;
  /** Use for home page hash + active matching */
  homeHash: string;
  /** Where the link goes from any route */
  to: string;
};

export const MARKETING_MAIN_NAV: MarketingNavItem[] = [
  { label: 'Features', homeHash: 'features', to: '/#features' },
  { label: 'Offline & sync', homeHash: 'sync', to: '/#sync' },
  { label: 'Platforms', homeHash: 'download', to: '/download' },
  { label: 'Who it’s for', homeHash: 'who', to: '/#who' },
  { label: 'FAQ', homeHash: 'faq', to: '/#faq' },
  { label: 'Pricing', homeHash: 'pricing', to: '/pricing' },
];
