CREATE OR REPLACE FUNCTION public.normalisasi_kunci_stt(
    p_stt text
)
RETURNS text
LANGUAGE sql
IMMUTABLE
STRICT
SECURITY INVOKER
SET search_path = ''
AS $$
    SELECT
        CASE
            WHEN pg_catalog.btrim(p_stt) ~ '^[0-9]+$'
            THEN
                'N:' || COALESCE(
                    NULLIF(
                        pg_catalog.ltrim(
                            pg_catalog.btrim(p_stt),
                            '0'
                        ),
                        ''
                    ),
                    '0'
                )
            ELSE
                'A:' || pg_catalog.upper(
                    pg_catalog.btrim(p_stt)
                )
        END;
$$;

REVOKE ALL ON FUNCTION public.normalisasi_kunci_stt(text)
FROM PUBLIC, anon;

GRANT EXECUTE ON FUNCTION public.normalisasi_kunci_stt(text)
TO authenticated;