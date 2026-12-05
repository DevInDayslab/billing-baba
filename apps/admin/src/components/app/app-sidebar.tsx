"use client";

import Link from "next/link";
import { usePathname } from "next/navigation";
import {
  CalendarClock,
  Gift,
  LayoutDashboard,
  ScrollText,
  ShieldCheck,
  Ticket,
  UserCog,
  Users,
} from "lucide-react";
import {
  Sidebar,
  SidebarContent,
  SidebarFooter,
  SidebarGroup,
  SidebarGroupContent,
  SidebarGroupLabel,
  SidebarHeader,
  SidebarMenu,
  SidebarMenuButton,
  SidebarMenuItem,
  SidebarRail,
} from "@/components/ui/sidebar";
import { Wordmark } from "@/components/brand";
import { UserMenu } from "@/components/app/user-menu";
import type { Admin } from "@/lib/types";

const NAV = [
  {
    label: "Overview",
    items: [{ href: "/", label: "Dashboard", icon: LayoutDashboard, permission: "dashboard.view" }],
  },
  {
    label: "Customers",
    items: [
      { href: "/accounts", label: "Accounts", icon: Users, permission: "accounts.view" },
      { href: "/licences", label: "Licence expiry", icon: CalendarClock, permission: "licences.view" },
    ],
  },
  {
    label: "Growth",
    items: [
      { href: "/coupons", label: "Coupons", icon: Ticket, permission: "coupons.view" },
      { href: "/referrals", label: "Referrals", icon: Gift, permission: "referrals.view" },
    ],
  },
  {
    label: "Team",
    items: [
      { href: "/admins", label: "Admin users", icon: UserCog, permission: "admins.view" },
      { href: "/roles", label: "Roles", icon: ShieldCheck, permission: "admins.view" },
    ],
  },
  {
    label: "System",
    items: [{ href: "/audit", label: "Audit log", icon: ScrollText, permission: "audit.view" }],
  },
] as const;

export function AppSidebar({ admin }: { admin: Admin }) {
  const pathname = usePathname();
  const isActive = (href: string) => (href === "/" ? pathname === "/" : pathname.startsWith(href));

  return (
    <Sidebar collapsible="icon" variant="inset">
      <SidebarHeader className="px-3 pt-4">
        <Wordmark />
      </SidebarHeader>
      <SidebarContent>
        {NAV.map((group) => {
          const items = group.items.filter((item) => admin.permissions.includes(item.permission));
          if (items.length === 0) return null;
          return (
            <SidebarGroup key={group.label}>
              <SidebarGroupLabel>{group.label}</SidebarGroupLabel>
              <SidebarGroupContent>
                <SidebarMenu>
                  {items.map((item) => (
                    <SidebarMenuItem key={item.href}>
                      <SidebarMenuButton
                        isActive={isActive(item.href)}
                        tooltip={item.label}
                        render={<Link href={item.href} />}
                      >
                        <item.icon />
                        <span>{item.label}</span>
                      </SidebarMenuButton>
                    </SidebarMenuItem>
                  ))}
                </SidebarMenu>
              </SidebarGroupContent>
            </SidebarGroup>
          );
        })}
      </SidebarContent>
      <SidebarFooter>
        <UserMenu admin={admin} />
      </SidebarFooter>
      <SidebarRail />
    </Sidebar>
  );
}
