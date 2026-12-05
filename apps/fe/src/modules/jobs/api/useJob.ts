import { useQuery } from "@tanstack/react-query";
import { getJob } from "./jobs.api";
import { jobKeys } from "./jobs.keys";

/** One job by id. Pass null to stay idle. */
export function useJob(id: bigint | null) {
  return useQuery({
    queryKey: jobKeys.detail(id ?? -1n),
    queryFn: () => getJob(id as bigint),
    enabled: id !== null,
    staleTime: 0,
    refetchOnWindowFocus: false,
  });
}
