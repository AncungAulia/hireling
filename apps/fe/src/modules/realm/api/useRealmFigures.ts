import { useQuery } from "@tanstack/react-query";
import { getRealmFigures } from "./realm.api";
import { realmKeys } from "./realm.keys";

/** The realm-wide figures, read once when the page loads. */
export function useRealmFigures() {
  return useQuery({
    queryKey: realmKeys.figures(),
    queryFn: getRealmFigures,
    staleTime: Infinity,
    refetchOnWindowFocus: false,
  });
}
