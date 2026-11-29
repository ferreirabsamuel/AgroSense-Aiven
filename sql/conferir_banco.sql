-- conferencia do agrosensea3, antes e depois de atualizar (so le: nao muda nada no banco)
-- uso, no prompt de comando: mysql -u root -p -t --default-character-set=utf8mb4 agrosensea3 < sql\conferir_banco.sql

-- 1. estados do solo: o id 3 deve se chamar adequado
select * from estado_solo;

-- 2. previsao_dados: deve ter ck_previsao_dados_cenario check (cenario >= 0) e nenhum check antigo (cenario > 0)
show create table previsao_dados\G

-- 3. avaliacao: fk_avaliacao_previsao deve terminar com on delete set null
show create table avaliacao\G

-- 4. procedure: as duas colunas do meio devem dar 1 (eto por hora com decimal(10,6) e o texto "mais de 7 dias");
--    character_set_client deve ser utf8mb4 (com outro valor, os acentos do motivo saem quebrados no painel)
select routine_name,
       routine_definition like '%v_eto_h decimal(10,6)%' as eto_hora_decimal_10_6,
       routine_definition like '%mais de 7 dias%' as texto_mais_de_7_dias,
       character_set_client
  from information_schema.routines
 where routine_schema = 'agrosensea3' and routine_name = 'avaliar_rega';

-- 5. constraints do alinhar_constraints.sql que faltam ("nenhuma" = nada falta)
select coalesce(group_concat(n.nome separator ', '), 'nenhuma') as constraints_que_faltam
  from (select 'uk_estacao_codigo' as nome union all select 'ck_estacao_lat' union all select 'ck_estacao_lon'
        union all select 'uk_sensor_estacao_prof' union all select 'ck_sensor_prof'
        union all select 'uk_leitura_solo_sensor_horario' union all select 'ck_leitura_solo_umidade'
        union all select 'uk_leitura_clima_estacao_horario' union all select 'ck_leitura_clima_chuva'
        union all select 'uk_previsao_quando' union all select 'ck_previsao_quando_horas'
        union all select 'ck_previsao_dados_cenario' union all select 'uk_previsao_dados'
        union all select 'ck_previsao_dados_chuva' union all select 'uk_parametro_solo'
        union all select 'ck_parametro_murcha' union all select 'ck_parametro_fracoes' union all select 'ck_parametro_corte'
        union all select 'uk_avaliacao_estacao_hora' union all select 'ck_avaliacao_recomendacao'
        union all select 'ck_avaliacao_cenarios') n
  left join information_schema.table_constraints t
    on t.table_schema = 'agrosensea3' and t.constraint_name = n.nome
 where t.constraint_name is null;

-- 6. tabelas e views: depois de criar a auditoria e usuarios, 14 base table e 2 views
show full tables;

-- 7. perfis: depois do perfis_acesso.sql e do criar_usuarios_mysql.py, 3 usuarios, cada um com o seu papel padrao
select count(*) as usuarios_com_papel_padrao,
       coalesce(group_concat(concat(user, '@', host, ' -> ', default_role_user) order by user separator '; '),
                'nenhum ainda') as detalhe
  from mysql.default_roles
 where user in ('agrosense_adm', 'agrosense_col', 'agrosense_ler');

-- 8. parametros do solo: uma linha vigente, com capacidade_campo 0.300, ponto_murcha 0.120, profundidade_mm 610,
--    fracao_gatilho 0.50, fracao_critica 0.75, chuva_minima_mm 5.00, fator_chuva_efetiva 0.75 e corte_cenarios 0.60
select * from parametro_solo;

-- 9. cadastro fixo, sem nada duplicado: 2 sensores (4 e 24 polegadas), 5 estados do solo
--    e 1 estacao (hyd01, 40.499, -107.181, fuso -07:00)
select * from sensor;
select count(*) as estados_do_solo from estado_solo;
select * from estacao;

-- 10. unidade da temperatura do solo: em outubro, de 10 a 18 = celsius; de 50 a 65 = fahrenheit.
--     compare com o comentario da coluna (so o comentario muda, e so depois de combinar)
select min(temperatura_solo), max(temperatura_solo) from leitura_solo;
select min(temperatura_solo) as minima_outubro, max(temperatura_solo) as maxima_outubro
  from leitura_solo where month(horario_utc) = 10;
select column_comment from information_schema.columns
 where table_schema = 'agrosensea3' and table_name = 'leitura_solo' and column_name = 'temperatura_solo';

-- 11. historico da avaliacao: fica como esta (os motivos antigos continuam com o texto da epoca;
--     nenhum comando da atualizacao reescreve a avaliacao). mostra o total e as 3 mais antigas
select count(*) as avaliacoes, min(avaliado_em) as primeira, max(avaliado_em) as ultima from avaliacao;
select avaliado_em, recomendacao, motivo from avaliacao order by avaliado_em limit 3;

-- 12. auditoria de observacoes: a tabela e a trigger devem existir depois de rodar auditoria_observacao_praga.sql
show create table auditoria_observacao_praga\G
show create trigger trg_observacao_praga_auditoria_au\G
