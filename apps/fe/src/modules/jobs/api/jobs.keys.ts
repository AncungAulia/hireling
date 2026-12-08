export const jobKeys = {
  all: ["jobs"] as const,
  detail: (id: bigint) => [...jobKeys.all, "detail", id.toString()] as const,
};
