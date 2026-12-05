export const profileKeys = {
  all: ["profiles"] as const,
  detail: (addr: string) => [...profileKeys.all, "detail", addr] as const,
};
