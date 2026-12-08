import { useQuery } from "@tanstack/react-query";
import { getProfile } from "./profiles.api";
import { profileKeys } from "./profiles.keys";

/** The profile of one address. Pass null to stay idle. Nothing is cached between lookups. */
export function useProfile(addr: string | null) {
  return useQuery({
    queryKey: profileKeys.detail(addr ?? ""),
    queryFn: () => getProfile(addr as string),
    enabled: addr !== null,
    staleTime: 0,
    refetchOnWindowFocus: false,
  });
}
