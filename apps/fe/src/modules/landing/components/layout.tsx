import { splitWords } from "@/lib/motion";
import { cn } from "@/lib/utils";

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
  fill = false,
  className,
  titleClassName,
}: {
  /** One string, or one string per line. */
  title: string | string[];
  children?: React.ReactNode;
  center?: boolean;
  /** The lead's words brighten one by one as the section scrolls in. The lead must be a string. */
  fill?: boolean;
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
        <p
          className="max-w-[40rem] text-base leading-[1.55] text-body md:text-lg"
          data-reveal={fill ? undefined : true}
          data-fill={fill || undefined}
        >
          {fill && typeof children === "string"
            ? splitWords(children).map((word, i) => (
                <span key={i}>
                  {i > 0 && " "}
                  <span data-fill-word>{word}</span>
                </span>
              ))
            : children}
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
