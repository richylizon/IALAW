import type { Db } from "../../lib/supabase";
import {
  failure,
  internalFailure,
  ok,
  type ServiceResult,
} from "../../lib/serviceResult";

export type LegalCorpusMatch = {
  source_id: string;
  chunk_id: string;
  title: string;
  citation: string | null;
  source_type: string;
  norm_number: string | null;
  court: string | null;
  resolution_number: string | null;
  decision_date: string | null;
  article: string | null;
  heading: string | null;
  chunk_text: string;
  rank: number;
};

const SOURCE_TYPES = [
  "constitution",
  "code",
  "law",
  "decree",
  "regulation",
  "jurisprudence",
  "doctrine",
] as const;

/** Search the shared Bolivian legal corpus, independently of private documents. */
export async function searchLegalCorpus(
  db: Db,
  args: {
    query: string;
    limit?: number;
    sourceType?: string | null;
  },
): Promise<ServiceResult<LegalCorpusMatch[]>> {
  const limit = args.limit ?? 10;
  const query = args.query?.trim();

  if (
    !query ||
    query.length < 2 ||
    query.length > 500 ||
    !Number.isInteger(limit) ||
    limit < 1 ||
    limit > 20 ||
    (args.sourceType != null &&
      !SOURCE_TYPES.includes(args.sourceType as (typeof SOURCE_TYPES)[number]))
  ) {
    return failure(
      "validation",
      "Use una búsqueda de 2–500 caracteres, un límite de 1–20 y un tipo de fuente válido.",
    );
  }

  const { data, error } = await db.rpc("search_legal_corpus", {
    p_query: query,
    p_limit: limit,
    p_source_type: args.sourceType ?? null,
  });

  if (error) return internalFailure(error);

  return ok((data ?? []) as LegalCorpusMatch[]);
}
