import { Outlet } from 'react-router-dom';
import { SiteFooter } from '../components/landing/sections';
import { SiteHeader } from '../components/landing/SiteHeader';

export function MarketingLayout() {
  return (
    <div className="min-h-screen bg-background text-foreground">
      <SiteHeader />
      <Outlet />
      <SiteFooter />
    </div>
  );
}
