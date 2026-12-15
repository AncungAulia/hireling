import { Button } from "@/components/ui/button";
import { splitWords } from "@/lib/motion";
import { cn } from "@/lib/utils";
import { FluteField } from "./FluteField";

/** The page column, as in the design: 16 px gutters on a phone, 40 px on a tablet, 1200 px wide on desktop. */
export function Container({ className, ...props }: React.ComponentProps<"div">) {
  return (
    <div className={cn("mx-auto w-full max-w-316 px-4 md:px-10 xl:px-8", className)} {...props} />
  );
}

export function SectionTitle({
  title,
  children,
  center = false,
  className,
  titleClassName,
}: {
  /** One string, or one string per line. */
  title: string | string[];
  children?: React.ReactNode;
  center?: boolean;
  className?: string;
  titleClassName?: string;
}) {
  return (
    <div className={cn("flex flex-col gap-5", center && "items-center text-center", className)}>
      <h2
        className={cn(
          "text-[2.25rem] leading-[1.06] font-medium tracking-[-1.5px] text-strong md:text-[3rem] xl:text-[3.5rem]",
          titleClassName,
        )}
      >
        <MaskWords lines={title} />
      </h2>
      {children && (
        <p className="max-w-[40rem] text-base leading-[1.55] text-body md:text-lg" data-reveal>
          {children}
        </p>
      )}
    </div>
  );
}

/** Marks a figure that is sample data, not read from the chain. */
export function ExampleTag({ className }: { className?: string }) {
  return (
    <span className={cn("text-[0.6875rem] font-semibold tracking-[0.6px] text-subtle", className)}>
      Example
    </span>
  );
}

/**
 * A live figure that could not be read (design: Landing · Live figures states, "Chain error"). The
 * section says so and offers a retry; it never shows a sample number instead.
 */
export function ChainError({ onRetry, className }: { onRetry?: () => void; className?: string }) {
  return (
    <div
      role="alert"
      className={cn(
        "flex flex-col gap-4 rounded-[22px] border border-(--tile-line) bg-(--tile-bg) p-5 sm:flex-row sm:items-center md:rounded-[28px] md:p-6",
        className,
      )}
    >
      <span
        className="flex size-10 shrink-0 items-center justify-center rounded-full bg-danger/15 font-bold text-danger"
        aria-hidden
      >
        !
      </span>
      <div className="flex flex-1 flex-col gap-0.5">
        <p className="text-lg text-strong">These figures could not be read from the chain.</p>
        <p className="text-sm text-body">Check your connection, then try again.</p>
      </div>
      {onRetry && (
        <Button size="lg" onClick={onRetry} className="self-start sm:self-auto">
          Try again
        </Button>
      )}
    </div>
  );
}

/**
 * A heading whose words rise from behind a mask as it scrolls in (see LandingMotion). Screen
 * readers get the whole sentence once; the split words are hidden from them.
 */
export function MaskWords({
  lines,
  breakClassName,
}: {
  lines: string | string[];
  /** Classes for the line breaks, e.g. to break only from md up. */
  breakClassName?: string;
}) {
  const list = typeof lines === "string" ? [lines] : lines;
  return (
    <>
      <span className="sr-only">{list.join(" ")}</span>
      <span aria-hidden data-words>
        {list.map((line, i) => (
          <span key={line}>
            {i > 0 && <br className={breakClassName} />}
            {i > 0 && " "}
            {splitWords(line).map((word, j) => (
              <span key={j}>
                {j > 0 && " "}
                <span className="-mb-[0.12em] inline-block overflow-hidden pb-[0.12em] align-top">
                  <span className="inline-block" data-word>
                    {word}
                  </span>
                </span>
              </span>
            ))}
          </span>
        ))}
      </span>
    </>
  );
}

/** The frames' flute pattern behind a section's content. The section needs `relative isolate`. */
export function SectionFlutes() {
  return <FluteField variant="section" className="pointer-events-none absolute inset-0 -z-10" />;
}
