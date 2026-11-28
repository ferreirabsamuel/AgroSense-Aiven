-- conferir_banco.sql do guia (passo 17): confere a instalacao do agrosensea3 e mostra OK ou FALHA em cada item
-- so le, nao muda nada. rode como root, com o agrosensea3 como banco padrao:
--   no workbench: abra este arquivo e clique no raio (sai uma tabela so, com uma linha por item)
--   no powershell: o guia\conferir_instalacao.ps1 roda este arquivo e mostra o resultado
-- o que cresce com a coleta (leituras, previsoes, avaliacoes) so confere o minimo
-- (nao confundir com o sql\conferir_banco.sql do projeto, que serve para atualizar um banco antigo)

select if(database() = 'agrosensea3', 'OK', 'FALHA') as resultado, '01 banco em uso' as item,
       coalesce(database(), 'nenhum') as encontrado, 'agrosensea3' as esperado
union all
select if(default_character_set_name = 'utf8mb4', 'OK', 'FALHA'), '02 conjunto de caracteres do banco',
       default_character_set_name, 'utf8mb4'
  from information_schema.schemata where schema_name = database()
union all
select if(count(*) = 13 and sum(table_name in ('estacao', 'sensor', 'leitura_solo', 'leitura_clima', 'clima_diario',
          'previsao_quando', 'previsao_dados', 'estado_solo', 'parametro_solo', 'praga', 'observacao_praga',
          'avaliacao', 'usuarios')) = 13, 'OK', 'FALHA'),
       '03 tabelas', concat(count(*), ': ', group_concat(table_name order by table_name separator ' ')),
       '13 (as 12 do tabelas.sql e a usuarios)'
  from information_schema.tables where table_schema = database() and table_type = 'BASE TABLE'
union all
select if(count(*) = 2 and sum(table_name in ('umidade_perfil_hora', 'umidade_atual')) = 2, 'OK', 'FALHA'),
       '04 views', concat(count(*), ': ', coalesce(group_concat(table_name order by table_name separator ' '), '')),
       '2: umidade_atual umidade_perfil_hora'
  from information_schema.views where table_schema = database()
union all
select if(count(*) = 1 and max(character_set_client) = 'utf8mb4', 'OK', 'FALHA'), '05 procedure avaliar_rega',
       concat(count(*), ' procedure(s), character_set_client ', coalesce(max(character_set_client), '-')),
       '1, utf8mb4 (senao o motivo sai com acento quebrado)'
  from information_schema.routines where routine_schema = database() and routine_name = 'avaliar_rega'
union all
select if(max(routine_definition like '%v_eto_h decimal(10,6)%' and routine_definition like '%mais de 7 dias%'
              and routine_definition like '%v_janela%'), 'OK', 'FALHA'),
       '06 procedure na versao final', if(count(*) = 0, 'nao existe', 'conferido o texto da procedure'),
       'eto por hora decimal(10,6), "mais de 7 dias" e janela "nas proximas N h"'
  from information_schema.routines where routine_schema = database() and routine_name = 'avaliar_rega'
union all
select if(count(*) = 0, 'OK', 'FALHA'), '07 triggers', count(*), '0 (o projeto nao usa trigger)'
  from information_schema.triggers where trigger_schema = database()
union all
select if(sum(constraint_type = 'PRIMARY KEY') = 13, 'OK', 'FALHA'), '08 chaves primarias',
       sum(constraint_type = 'PRIMARY KEY'), '13 (uma por tabela)'
  from information_schema.table_constraints where table_schema = database()
union all
select if(sum(constraint_type = 'UNIQUE') = 13, 'OK', 'FALHA'), '09 unique', sum(constraint_type = 'UNIQUE'),
       '13 (uma por tabela)'
  from information_schema.table_constraints where table_schema = database()
union all
select if(sum(constraint_type = 'FOREIGN KEY') = 13, 'OK', 'FALHA'), '10 chaves estrangeiras',
       sum(constraint_type = 'FOREIGN KEY'), '13'
  from information_schema.table_constraints where table_schema = database()
union all
select if(sum(constraint_type = 'CHECK') in (20, 21), 'OK', 'FALHA'), '11 check', sum(constraint_type = 'CHECK'),
       '20 (21 num banco antigo atualizado pelo alinhar_constraints.sql)'
  from information_schema.table_constraints where table_schema = database()
union all
select if(count(*) = 1 and max(delete_rule) = 'SET NULL', 'OK', 'FALHA'), '12 fk_avaliacao_previsao',
       coalesce(max(delete_rule), 'nao existe'), 'set null (apagar uma previsao nao apaga a avaliacao)'
  from information_schema.referential_constraints
 where constraint_schema = database() and constraint_name = 'fk_avaliacao_previsao'
union all
select if(count(distinct table_name, index_name) = 30, 'OK', 'FALHA'), '13 indices',
       count(distinct table_name, index_name), '30 (13 primarias, 13 unique e 4 criados pelo mysql para chave estrangeira)'
  from information_schema.statistics where table_schema = database()
union all
select if(count(*) = 1 and max(latitude) = 40.499 and max(longitude) = -107.181 and max(fuso_utc) = '-07:00', 'OK', 'FALHA'),
       '14 estacao', concat(count(*), ' linha(s): ', coalesce(group_concat(codigo), '-')), '1: HYD01, 40.499, -107.181, -07:00'
  from estacao
union all
select if(count(*) = 2 and group_concat(profundidade_solo order by profundidade_solo) = '4,24', 'OK', 'FALHA'),
       '15 sensores', concat(count(*), ': ', coalesce(group_concat(profundidade_solo order by profundidade_solo), '-')),
       '2: 4,24 (polegadas)'
  from sensor
union all
select if(group_concat(nome order by id_estado_solo) = 'cheio,umido,adequado,seco,muito seco', 'OK', 'FALHA'),
       '16 estados do solo', coalesce(group_concat(nome order by id_estado_solo), '-'), 'cheio,umido,adequado,seco,muito seco'
  from estado_solo
union all
select if(count(*) = 1 and max(concat_ws('/', capacidade_campo, ponto_murcha, profundidade_mm, fracao_gatilho, fracao_critica,
          chuva_minima_mm, fator_chuva_efetiva, corte_cenarios)) = '0.300/0.120/610/0.50/0.75/5.00/0.75/0.60', 'OK', 'FALHA'),
       '17 parametros da rega', concat(count(*), ' linha(s): ', coalesce(max(concat_ws('/', capacidade_campo, ponto_murcha,
          profundidade_mm, fracao_gatilho, fracao_critica, chuva_minima_mm, fator_chuva_efetiva, corte_cenarios)), '-')),
       '1: 0.300/0.120/610/0.50/0.75/5.00/0.75/0.60'
  from parametro_solo
union all
select if(count(*) = 3, 'OK', 'FALHA'), '18 pragas do catalogo', concat(count(*), ': ', group_concat(nome_cientifico order by id_praga)),
       '3: Hypera postica, Spodoptera frugiperda, Helicoverpa zea'
  from praga
union all
select if(count(*) = 405, 'OK', 'FALHA'), '19 visitas simuladas', count(*), '405 (origem simulado, fase larva)'
  from observacao_praga where origem = 'simulado' and estagio = 'larva'
union all
select if(count(*) >= 5416 and min(data) = '2012-01-01', 'OK', 'FALHA'), '20 clima diario',
       concat(count(*), ' dias, de ', coalesce(min(data), '-'), ' a ', coalesce(max(data), '-')),
       '5416 dias do csv (2012-01-01 a 2026-10-29) e mais os da coleta'
  from clima_diario
union all
select if(count(*) > 0, 'OK', 'FALHA'), '21 clima de hora em hora', concat(count(*), ' horas, ate ', coalesce(max(horario_utc), '-')),
       'mais de 0 (vem da coleta)'
  from leitura_clima
union all
select if(count(distinct id_sensor) = 2, 'OK', 'FALHA'), '22 umidade do solo',
       concat(count(*), ' leituras de ', count(distinct id_sensor), ' sensores, ate ', coalesce(max(horario_utc), '-')),
       'leituras dos 2 sensores (vem da coleta)'
  from leitura_solo
union all
select if(max(q.horas_janela) = 72 and count(d.id_previsao_dados) = 31 * 72, 'OK', 'FALHA'), '23 ultima previsao',
       concat(coalesce(max(q.horas_janela), 0), ' h, ', count(d.id_previsao_dados), ' linhas'), '72 h, 2232 linhas (31 cenarios x 72 h)'
  from (select id_previsao_quando, horas_janela from previsao_quando order by buscada_em desc limit 1) q
  left join previsao_dados d on d.id_previsao_quando = q.id_previsao_quando
union all
select if(count(*) > 0 and timestampdiff(minute, max(avaliado_em), utc_timestamp()) < 8 * 60, 'OK', 'FALHA'),
       '24 avaliacao da rega', concat(count(*), ' avaliacao(oes), a ultima em ', coalesce(max(avaliado_em), '-'), ' utc'),
       'pelo menos 1, a ultima com menos de 8 h'
  from avaliacao
union all
select if(count(*) >= 1, 'OK', 'FALHA'), '25 administrador do login', count(*), '1 ou mais (auth.py, passo 13)'
  from usuarios where perfil = 'administrador' and ativo
union all
select if(count(*) = 3, 'OK', 'FALHA'), '26 papeis do mysql',
       concat(count(*), ': ', coalesce(group_concat(user order by user separator ' '), '-')),
       '3: agrosense_admin agrosense_coleta agrosense_leitura'
  from mysql.user where user in ('agrosense_admin', 'agrosense_coleta', 'agrosense_leitura') and account_locked = 'y'
union all
select if(count(*) = 3, 'OK', 'FALHA'), '27 usuarios do mysql com papel padrao',
       concat(count(*), ': ', coalesce(group_concat(concat(user, '->', default_role_user) order by user separator ' '), '-')),
       '3: agrosense_adm, agrosense_col e agrosense_ler'
  from mysql.default_roles where user in ('agrosense_adm', 'agrosense_col', 'agrosense_ler')
union all
select if(count(*) = 1, 'OK', 'FALHA'), '28 coleta pode rodar a procedure', count(*), '1 (execute em avaliar_rega)'
  from mysql.procs_priv where user = 'agrosense_coleta' and db = 'agrosensea3' and routine_name = 'avaliar_rega'
union all
select if(count(*) = 14 and sum(table_name = 'usuarios') = 0, 'OK', 'FALHA'), '29 leitura so le o projeto',
       concat(count(*), ' tabelas/views com select'), '14 (12 tabelas + 2 views, sem a usuarios)'
  from mysql.tables_priv where user = 'agrosense_leitura' and db = 'agrosensea3' and table_priv = 'select'
union all
select if(count(*) = 1, 'OK', 'FALHA'), '30 administrador pode tudo no banco', count(*), '1 (all privileges em agrosensea3)'
  from mysql.db where user = 'agrosense_admin' and db = 'agrosensea3' and drop_priv = 'y'
order by item;
