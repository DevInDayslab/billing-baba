# Billing Baba Admin

Internal console for licences, coupons, accounts and admin users. Next.js (App Router) + Tailwind + shadcn/ui, deployed on Vercel.

It is a thin, server-rendered client of the Billing Baba API (`/api/v1/admin/*`). The browser never talks to the API directly: pages and server actions call it from the Next.js server using a session token kept in an httpOnly cookie. **All authorisation happens in the API**; hiding nav items here is cosmetic.

Setup, environment variables, first-admin bootstrap and Vercel settings: [`docs/admin-panel.md`](../../docs/admin-panel.md).

```bash
cp .env.example .env.local   # point ADMIN_API_BASE_URL at your API
bun install
bun run dev                   # http://localhost:3000
bun run build                 # production build
```
