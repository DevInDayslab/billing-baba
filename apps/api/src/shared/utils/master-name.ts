/** Party and item master names are stored in uppercase. */
export function normalizeMasterName(value: string | undefined | null): string {
  if (!value?.trim()) {
    return value?.trim() ?? '';
  }
  return value.trim().toUpperCase();
}
