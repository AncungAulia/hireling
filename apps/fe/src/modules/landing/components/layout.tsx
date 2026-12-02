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
  className,
  titleClassName,
}: {
  title: React.ReactNode;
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
        {title}
      </h2>
      {children && (
        <p className="max-w-[40rem] text-base leading-[1.55] text-body md:text-lg">{children}</p>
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
