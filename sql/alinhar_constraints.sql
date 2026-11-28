-- constraints esperadas pelo projeto, para um banco criado com a versao antiga das tabelas
-- como usar (uma linha por vez, no workbench):
--   1. faca backup: mysqldump -u root -p --routines agrosensea3 > backup_antes_alinhar.sql
--   2. confira o que ja existe: show create table nome_da_tabela;
--   3. rode so os comandos das constraints que faltam; os que ja existem dao erro e podem ser pulados
--   4. se um comando recusar por causa de dados existentes, nao apague dados: mostre a linha problematica a samuel
-- constraints sem nome (ex.: previsao_dados_chk_1) precisam de drop check com o nome que o show create table mostrar

alter table estacao add constraint uk_estacao_codigo unique (codigo);
alter table estacao add constraint ck_estacao_lat check (latitude between -90 and 90);
alter table estacao add constraint ck_estacao_lon check (longitude between -180 and 180);

alter table sensor add constraint uk_sensor_estacao_prof unique (id_estacao, profundidade_solo);
alter table sensor add constraint ck_sensor_prof check (profundidade_solo > 0);

alter table leitura_solo add constraint uk_leitura_solo_sensor_horario unique (id_sensor, horario_utc);
alter table leitura_solo add constraint ck_leitura_solo_umidade check (umidade_solo between 0 and 1);

alter table leitura_clima add constraint uk_leitura_clima_estacao_horario unique (id_estacao, horario_utc);
alter table leitura_clima add constraint ck_leitura_clima_chuva check (chuva_mm >= 0);

alter table previsao_quando add constraint uk_previsao_quando unique (id_estacao, buscada_em, modelo);
alter table previsao_quando add constraint ck_previsao_quando_horas check (horas_janela > 0);

-- o cenario 0 (controle) e valido: troque o check antigo (cenario > 0)
-- alter table previsao_dados drop check previsao_dados_chk_1;
alter table previsao_dados add constraint ck_previsao_dados_cenario check (cenario >= 0);
alter table previsao_dados add constraint uk_previsao_dados unique (id_previsao_quando, cenario, horario_utc);
alter table previsao_dados add constraint ck_previsao_dados_chuva check (chuva_mm >= 0);

alter table parametro_solo add constraint uk_parametro_solo unique (id_estacao, vigente_desde);
alter table parametro_solo add constraint ck_parametro_murcha check (ponto_murcha < capacidade_campo);
alter table parametro_solo add constraint ck_parametro_fracoes check (fracao_gatilho < fracao_critica and fracao_critica <= 1);
alter table parametro_solo add constraint ck_parametro_corte check (corte_cenarios between 0 and 1);

alter table avaliacao add constraint uk_avaliacao_estacao_hora unique (id_estacao, avaliado_em);
alter table avaliacao add constraint ck_avaliacao_recomendacao check (recomendacao in ('nao regar', 'regar', 'aguardar'));
alter table avaliacao add constraint ck_avaliacao_cenarios check (cenarios_cobrem <= cenarios_total);
-- a chave da previsao deve usar on delete set null (confira o nome em show create table avaliacao)
-- alter table avaliacao drop foreign key nome_da_chave_atual;
-- alter table avaliacao add constraint fk_avaliacao_previsao foreign key (id_previsao_quando)
--   references previsao_quando (id_previsao_quando) on delete set null;
