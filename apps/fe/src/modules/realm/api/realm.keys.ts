export const realmKeys = {
  all: ["realm"] as const,
  figures: () => [...realmKeys.all, "figures"] as const,
};
