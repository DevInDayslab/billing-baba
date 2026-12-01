"use client";

import { Trash2 } from "lucide-react";
import { deleteRoleAction } from "@/actions/admin-actions";
import { FormDialog } from "@/components/app/form-dialog";
import { Button } from "@/components/ui/button";

export function DeleteRoleButton({ id, name, userCount }: { id: string; name: string; userCount: number }) {
  return (
    <FormDialog
      trigger={<Button variant="ghost" size="sm" className="text-destructive"><Trash2 /> Delete</Button>}
      title={`Delete ${name}?`}
      description={userCount > 0 ? `${userCount} admin(s) still use this role. Move them to another role first.` : "This cannot be undone. The role is removed; no admins are affected."}
      submitLabel="Delete role"
      destructive
      successMessage="Role deleted"
      onSubmit={() => deleteRoleAction(id)}
    >
      <span className="sr-only">Confirm deletion</span>
    </FormDialog>
  );
}
