import { cn } from "@/lib/utils";

/** The page column: 1200 px wide on desktop, 20 px gutters on a phone. */
export function Container({ className, ...props }: React.ComponentProps<"div">) {
  return <div className={cn("mx-auto w-full max-w-316 px-5 md:px-8", className)} {...props} />;
}

export function SectionTitle({
  title,
  children,
  center = false,
  className,
}: {
  title: string;
  children?: React.ReactNode;
  center?: boolean;
  className?: string;
}) {
  return (
    <div className={cn("flex flex-col gap-4", center && "items-center text-center", className)}>
      <h2 className="text-[2rem] leading-[1.1] font-normal tracking-[-0.035em] text-strong md:text-[2.75rem]">
        {title}
      </h2>
      {children && <p className="max-w-[40ch] text-base leading-relaxed text-body">{children}</p>}
    </div>
  );
}

/** Marks a figure that is sample data, not read from the chain. */
export function ExampleTag({ className }: { className?: string }) {
  return <span className={cn("text-xs font-semibold text-subtle", className)}>Example</span>;
}
