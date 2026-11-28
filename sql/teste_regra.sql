-- teste da regra de rega; rode SO num schema de teste (ex.: agrosensea3_teste), nunca no agrosensea3
-- preparo do schema de teste: tabelas.sql, views_dados.sql e procedure_rega.sql, nessa ordem
-- uso: mysql -u root -p agrosensea3_teste < teste_regra.sql

-- o workbench liga o "safe updates", que recusa os update sem where por chave usados abaixo;
-- isto desliga so nesta conexao (o banco real nao muda)
set sql_safe_updates = 0;

set @e = (select id_estacao from estacao where codigo = 'HYD01');

-- solo: sensores com 0.16 e 0.18 -> perfil 0.17 -> deplecao de 79,3 mm (estado seco)
insert into leitura_solo (id_sensor, umidade_solo, horario_utc)
select s.id_sensor, if(s.profundidade_solo = 4, 0.16, 0.18), t.h
from sensor s
join (select '2026-10-13 20:00:00' h union select '2026-10-13 21:00:00' union select '2026-10-13 22:00:00') t;

-- clima: eto de 1,7 mm por dia
insert into leitura_clima (id_estacao, horario_utc, chuva_mm, eto_mm)
with recursive n(i) as (select 0 union all select i + 1 from n where i < 23)
select @e, date_add('2026-10-13 22:00:00', interval -i hour), 0, 1.7 / 24 from n;

-- previsao: 31 cenarios (0 a 30); 45 mm na 3a hora para cenarios 0 a 8, 5 mm para os demais
insert into previsao_quando (id_estacao, buscada_em, modelo, inicio_janela_utc, horas_janela)
values (@e, '2026-10-13 23:00:00', 'ncep_gefs025', '2026-10-13 23:00:00', 24);
set @pq = last_insert_id();
insert into previsao_dados (id_previsao_quando, cenario, horario_utc, chuva_mm)
with recursive c(n) as (select 0 union all select n + 1 from c where n < 30),
h(k) as (select 1 union all select k + 1 from h where k < 24)
select @pq, c.n, date_add('2026-10-13 23:00:00', interval h.k hour),
       case when c.n <= 8 and h.k = 3 then 45 when c.n > 8 and h.k = 3 then 5 else 0 end
from c join h;

-- 1) esperado: regar, 9 de 31 cenarios (29% < 60%), chuva necessaria ~39,77 mm
call avaliar_rega('HYD01');
do sleep(1);

-- 2) 20 cenarios com 45 mm: esperado aguardar, 20 de 31
update previsao_dados set chuva_mm = 45 where cenario <= 19 and horario_utc = '2026-10-14 02:00:00';
call avaliar_rega('HYD01');
do sleep(1);

-- 3) solo mais umido (0.22): esperado nao regar, deplecao 48,80 mm abaixo do gatilho de 54,90 mm
update leitura_solo set umidade_solo = 0.22;
call avaliar_rega('HYD01');
do sleep(1);

-- 4) solo muito seco (0.13): esperado regar, deplecao 103,70 mm acima do nivel critico de 82,35 mm
update leitura_solo set umidade_solo = 0.13;
call avaliar_rega('HYD01');
do sleep(1);

-- 5) folga de 0,6 mm (0.166) e chuva so na hora 22, depois do nivel critico (~8,7 h): esperado regar com 0 cenarios
update leitura_solo set umidade_solo = 0.166;
update previsao_dados set chuva_mm = 0;
update previsao_dados set chuva_mm = 60 where horario_utc = '2026-10-14 21:00:00';
call avaliar_rega('HYD01');
do sleep(1);

-- 6) solo encharcado (0.33, acima da capacidade de campo): esperado nao regar, estado cheio, deplecao 0,00 (nunca negativa);
--    a previsao nao entra na decisao
update leitura_solo set umidade_solo = 0.33;
call avaliar_rega('HYD01');

-- resumo: devem existir 6 avaliacoes, na ordem regar, aguardar, nao regar, regar, regar, nao regar
select id_avaliacao, recomendacao, cenarios_cobrem, cenarios_total, deplecao_mm, motivo from avaliacao order by id_avaliacao;
