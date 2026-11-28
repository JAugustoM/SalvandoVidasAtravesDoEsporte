CREATE OR REPLACE FUNCTION public.registrar_aula_completa(
    p_turma_id integer,
    p_data date,
    p_voluntario uuid,
    p_observacao text,
    p_alunos_presentes integer[]
) RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
AS $function$
DECLARE
    v_voluntario_id UUID;
BEGIN
    IF auth.uid() IS NULL THEN
        RAISE EXCEPTION 'Acesso negado: Usuário não autenticado.';
    END IF;
    -- 1. Salva a observação da aula (Upsert: insere ou atualiza se já existir)
    INSERT INTO observacoes (voluntario, turma_id, data, observacao)
    VALUES (p_voluntario, p_turma_id, p_data, p_observacao)
    ON CONFLICT ON CONSTRAINT observacoes_turma_data_key
    DO UPDATE SET
        observacao = EXCLUDED.observacao,
        voluntario = EXCLUDED.voluntario; -- Opcional: atualiza qual voluntário editou por último

    -- 2. Remove as presenças antigas de quem NÃO está na lista de presentes de hoje
    DELETE FROM presencas
    WHERE turma_id = p_turma_id
      AND data = p_data
      AND NOT (aluno_id = ANY(p_alunos_presentes));

    -- 3. Insere as novas presenças, ignorando as que já existem
    INSERT INTO presencas (aluno_id, turma_id, data)
    SELECT unnest(p_alunos_presentes), p_turma_id, p_data
    ON CONFLICT ON CONSTRAINT presencas_aluno_turma_data_key DO NOTHING;
END;
$function$;
