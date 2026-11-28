CREATE OR REPLACE FUNCTION public.registrar_devolucao(
    p_emprestimo_id uuid,
    p_com_dano boolean,
    p_motivo_dano text DEFAULT 'Devolvido com dano'::text
) RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
AS $function$
DECLARE
    v_cor text;
    v_tamanho text;
BEGIN
    IF auth.uid() IS NULL THEN
        RAISE EXCEPTION 'Acesso negado: Usuário não autenticado.';
    END IF;

    UPDATE public.emprestimos
    SET data_devolucao = CURRENT_DATE
    WHERE id = p_emprestimo_id AND data_devolucao IS NULL
    RETURNING cor, tamanho INTO v_cor, v_tamanho;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Não é possível registrar devolução de kimono que não esteja emprestado.';
    END IF;

    IF p_com_dano THEN
        INSERT INTO public.perdas (cor, tamanho, quantidade, motivo)
        VALUES (v_cor, v_tamanho, 1, p_motivo_dano); 
    END IF;
END;
$function$;
