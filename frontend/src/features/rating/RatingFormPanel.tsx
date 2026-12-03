import { zodResolver } from "@hookform/resolvers/zod";
import { ThumbsDown } from "lucide-react";
import { Controller, useForm } from "react-hook-form";
import {
  useAccount,
  useRateItem,
  useRateSeries,
  useRemoveRating,
  useRemoveSeriesRating,
} from "../../api/hooks";
import { NoteField } from "../../components/domain/NoteField";
import { RecommendToggle } from "../../components/domain/RecommendToggle";
import { ScoreSlider } from "../../components/domain/ScoreSlider";
import { messageFor } from "../../components/domain/StateViews";
import { Button } from "../../components/ui/Button";
import { hasSomething, type RatingForm, ratingSchema } from "../../lib/ratings";

interface Props {
  /** The book's id, or the series' when `series` is set. */
  itemId: string;
  /** Rate a series as a whole rather than a book. */
  series?: boolean;
  /** The viewer's existing rating, if any; the form edits it. A recommendation may have no score. */
  existing?:
    | {
        score?: number | null;
        note: string;
        recommended: boolean;
        noteShared: boolean;
        notForMe?: boolean;
      }
    | undefined;
  onDone?: () => void;
}

/** Rate, change or remove my rating of one book. */
export function RatingFormPanel({ itemId, series = false, existing, onDone }: Props) {
  // Both are always made (hooks can't be chosen at run time); the one for what's rated is used.
  const rateBook = useRateItem();
  const rateSeries = useRateSeries();
  const removeBook = useRemoveRating();
  const removeSeries = useRemoveSeriesRating();
  const rate = series ? rateSeries : rateBook;
  // A new note starts shared when I said so in my settings.
  const account = useAccount();
  const remove = series ? removeSeries : removeBook;
  const {
    control,
    register,
    handleSubmit,
    watch,
    setValue,
    formState: { errors },
  } = useForm<RatingForm>({
    resolver: zodResolver(ratingSchema),
    defaultValues: {
      score: existing?.score ?? undefined,
      note: existing?.note ?? "",
      recommended: existing?.recommended ?? false,
      noteShared: existing?.noteShared ?? account.data?.shareNotesByDefault ?? false,
    },
  });
  const note = watch("note");
  const score = watch("score");
  const recommended = watch("recommended");

  const submit = handleSubmit((values) =>
    rate.mutate(
      { itemId, ...values, score: values.score ?? null },
      { onSuccess: () => onDone?.() },
    ),
  );
  // Not for me saves at once, with no score and no recommendation; a note written here goes with it.
  const notForMe = () =>
    rate.mutate(
      {
        itemId,
        score: null,
        note,
        recommended: false,
        noteShared: watch("noteShared"),
        notForMe: true,
      },
      { onSuccess: () => onDone?.() },
    );
  const what = series ? "series" : "book";

  return (
    <form onSubmit={submit} noValidate className="space-y-5">
      <div>
        <Controller
          control={control}
          name="score"
          render={({ field }) => (
            <ScoreSlider
              // the watched value: a cleared field reads back as its default otherwise
              value={score}
              onChange={field.onChange}
            />
          )}
        />
        {score !== undefined && (
          <div className="mt-1 text-center">
            <Button variant="ghost" onClick={() => setValue("score", undefined)}>
              Clear score
            </Button>
          </div>
        )}
        {score === undefined && recommended && (
          <p className="mt-1 text-center text-sm text-muted">No score: recommended without one.</p>
        )}
      </div>

      <div className="space-y-2">
        <NoteField {...register("note")} value={note} error={errors.note?.message} />
        {note.trim() !== "" && (
          <label className="flex items-start gap-2 text-sm">
            <input
              type="checkbox"
              {...register("noteShared")}
              className="mt-0.5 h-4 w-4 accent-[var(--color-accent)]"
            />
            <span>
              Share my note with everyone
              <span className="block text-xs text-muted">
                {recommended
                  ? "Off: everyone sees your score and recommendation, but the note is yours alone."
                  : "On: others see just the note, on this book's page. Your score stays yours."}
              </span>
            </span>
          </label>
        )}
      </div>

      <Controller
        control={control}
        name="recommended"
        render={({ field }) => (
          <RecommendToggle checked={field.value} onChange={field.onChange} what={what} />
        )}
      />

      {existing?.notForMe ? (
        <p className="flex items-center gap-2 rounded-lg border border-border bg-surface p-3 text-sm">
          <ThumbsDown aria-hidden="true" className="h-4 w-4 shrink-0 text-muted" />
          <span>
            You marked this {what} not for you, so it stays out of your Rate tab and what others
            recommend. Give it a score or recommend it to change that.
          </span>
        </p>
      ) : (
        <div className="flex items-center gap-3">
          <Button variant="secondary" disabled={rate.isPending} onClick={notForMe}>
            <ThumbsDown aria-hidden="true" className="h-4 w-4" />
            Not for me
          </Button>
          <p className="text-sm text-muted">
            No score. Only you see it; the {what} stops coming up for you.
          </p>
        </div>
      )}

      {(rate.isError || remove.isError) && (
        <p role="alert" className="text-sm text-danger">
          {messageFor(rate.error ?? remove.error)}
        </p>
      )}

      <div className="flex gap-3">
        {/* Nothing to save until there's a score, a recommendation, or a note. */}
        <Button
          type="submit"
          className="flex-1"
          disabled={rate.isPending || !hasSomething({ score, recommended, note })}
        >
          {rate.isPending ? "Saving…" : existing ? "Update rating" : "Save rating"}
        </Button>
        {existing && (
          <Button
            variant="secondary"
            disabled={remove.isPending}
            onClick={() => remove.mutate(itemId, { onSuccess: () => onDone?.() })}
          >
            Remove
          </Button>
        )}
      </div>
    </form>
  );
}
