import { useQuery } from "@tanstack/react-query";
import { getParams } from "./params.api";
import { paramsKeys } from "./params.keys";

/** Constants never change for a deployed version, so they are read once. */
export function useParams() {
  return useQuery({
    queryKey: paramsKeys.all,
    queryFn: getParams,
    staleTime: Infinity,
    refetchOnWindowFocus: false,
  });
}
