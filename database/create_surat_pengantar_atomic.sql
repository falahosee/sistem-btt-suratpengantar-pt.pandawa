CREATE OR REPLACE FUNCTION public.create_surat_pengantar_atomic(
    p_dari text,
    p_tujuan text,
    p_tanggal date,
    p_petugas text,
    p_details jsonb
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = ''
AS $$
DECLARE
    v_surat_id bigint;
    v_nomor_surat varchar;
    v_detail jsonb;
    v_stt text;
    v_kunci_stt text;
    v_penerima text;
    v_pengirim text;
    v_colli integer;
    v_berat numeric;
    v_biaya numeric;
    v_seen_stt text[] := ARRAY[]::text[];
BEGIN
    -- Validasi dokumen utama.
    IF p_tanggal IS NULL THEN
        RAISE EXCEPTION 'Tanggal pengiriman wajib diisi';
    END IF;

    -- Harus ada minimal satu rincian.
    IF p_details IS NULL
       OR jsonb_typeof(p_details) <> 'array'
       OR jsonb_array_length(p_details) = 0 THEN
        RAISE EXCEPTION
            'Minimal satu rincian kiriman diperlukan';
    END IF;

    -- Validasi seluruh rincian sebelum menyimpan.
    FOR v_detail IN
        SELECT value
        FROM jsonb_array_elements(p_details)
    LOOP
        IF jsonb_typeof(v_detail) <> 'object' THEN
            RAISE EXCEPTION 'Format rincian tidak valid';
        END IF;

        v_stt := btrim(COALESCE(v_detail->>'stt', ''));
        v_penerima := btrim(COALESCE(v_detail->>'penerima', ''));
        v_pengirim := btrim(COALESCE(v_detail->>'pengirim', ''));

        IF v_stt = '' OR v_penerima = '' OR v_pengirim = '' THEN
            RAISE EXCEPTION
                'STT, penerima, dan pengirim wajib diisi';
        END IF;

        v_kunci_stt := public.normalisasi_kunci_stt(v_stt);

        IF v_kunci_stt = ANY(v_seen_stt) THEN
            RAISE EXCEPTION
                'STT duplikat dalam satu Surat Pengantar: %',
                v_stt;
        END IF;

        v_seen_stt := array_append(v_seen_stt, v_kunci_stt);

        v_colli := (v_detail->>'jumlah_colli')::integer;

        IF v_colli IS NULL OR v_colli <= 0 THEN
            RAISE EXCEPTION 'Jumlah colli harus lebih dari nol';
        END IF;

        v_berat := NULLIF(v_detail->>'berat', '')::numeric;
        v_biaya := NULLIF(v_detail->>'biaya', '')::numeric;

        IF v_berat < 0 OR v_biaya < 0 THEN
            RAISE EXCEPTION 'Berat dan biaya tidak boleh negatif';
        END IF;

        IF v_biaya IS NOT NULL AND v_biaya <> trunc(v_biaya) THEN
            RAISE EXCEPTION 'Biaya harus berupa bilangan bulat';
        END IF;
    END LOOP;

    -- Simpan dokumen utama.
    -- Nomor surat dibuat oleh trigger yang sudah ada.
    INSERT INTO public.surat_pengantar (
        dari,
        tujuan,
        tanggal_pengiriman,
        petugas
    )
    VALUES (
        NULLIF(btrim(p_dari), ''),
        NULLIF(btrim(p_tujuan), ''),
        p_tanggal,
        NULLIF(btrim(p_petugas), '')
    )
    RETURNING
        surat_pengantar.id,
        surat_pengantar.nomor_surat
    INTO v_surat_id, v_nomor_surat;

    -- Simpan seluruh rincian dalam transaksi yang sama.
    FOR v_detail IN
        SELECT value
        FROM jsonb_array_elements(p_details)
    LOOP
        INSERT INTO public.surat_pengantar_detail (
            surat_pengantar_id,
            stt,
            penerima,
            pengirim,
            jumlah_colli,
            berat,
            biaya,
            keterangan
        )
        VALUES (
            v_surat_id,
            btrim(v_detail->>'stt'),
            btrim(v_detail->>'penerima'),
            btrim(v_detail->>'pengirim'),
            (v_detail->>'jumlah_colli')::integer,
            NULLIF(v_detail->>'berat', '')::numeric,
            NULLIF(v_detail->>'biaya', '')::numeric,
            NULLIF(btrim(v_detail->>'keterangan'), '')
        );
    END LOOP;

    RETURN jsonb_build_object(
        'id', v_surat_id,
        'nomor_surat', v_nomor_surat
    );
END;
$$;

-- Batasi pemanggilan RPC ke pengguna yang login.
REVOKE ALL ON FUNCTION public.create_surat_pengantar_atomic(
    text, text, date, text, jsonb
) FROM PUBLIC, anon;

GRANT EXECUTE ON FUNCTION public.create_surat_pengantar_atomic(
    text, text, date, text, jsonb
) TO authenticated;
