import { Lock, TriangleAlert } from "lucide-react";
import { Card, CardContent } from "@/components/ui/card";

export function LoadError({ status, message }: { status: number; message: string }) {
  const denied = status === 403;
  const Icon = denied ? Lock : TriangleAlert;
  return (
    <Card>
      <CardContent className="flex flex-col items-center gap-2 py-14 text-center">
        <span className="grid size-10 place-items-center rounded-full bg-muted text-muted-foreground">
          <Icon className="size-5" />
        </span>
        <h2 className="text-sm font-medium">
          {denied ? "You don’t have access to this" : "Couldn’t load this page"}
        </h2>
        <p className="max-w-sm text-sm text-muted-foreground">
          {denied ? "Ask a super admin to grant the required permission to your role." : message}
        </p>
      </CardContent>
    </Card>
  );
}

export function EmptyRow({ children }: { children: React.ReactNode }) {
  return <p className="py-10 text-center text-sm text-muted-foreground">{children}</p>;
}
