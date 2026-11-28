create table estacao (
  id_estacao int not null auto_increment,
  codigo varchar(10) not null comment 'codigo da estacao na coagmet, ex.: hyd01',
  nome varchar(100) not null,
  latitude decimal(9,6) not null comment 'graus; a previsao usa para achar o ponto',
  longitude decimal(9,6) not null,
  fuso_utc varchar(6) not null comment 'fuso local da estacao, ex.: -07:00',
  primary key (id_estacao),
  unique key uk_estacao_codigo (codigo),
  constraint ck_estacao_lat check (latitude between -90 and 90),
  constraint ck_estacao_lon check (longitude between -180 and 180)
);
create table sensor (
  id_sensor int not null auto_increment,
  id_estacao int not null,
  profundidade_solo tinyint unsigned not null comment 'profundidade do sensor, em polegadas',
  primary key (id_sensor),
  unique key uk_sensor_estacao_prof (id_estacao, profundidade_solo),
  constraint fk_sensor_estacao foreign key (id_estacao) references estacao (id_estacao),
  constraint ck_sensor_prof check (profundidade_solo > 0)
);
create table leitura_solo (
  id_leitura_solo int not null auto_increment,
  id_sensor int not null,
  umidade_solo decimal(4,3) null comment 'umidade volumetrica, m3/m3',
  condutividade decimal(5,2) null comment 'condutividade eletrica, ds/m (coagmet em unidades metricas)',
  temperatura_solo decimal(5,2) null comment 'temperatura do solo, em graus celsius (coagmet em unidades metricas)',
  horario_utc datetime not null comment 'hora da leitura, em utc',
  primary key (id_leitura_solo),
  unique key uk_leitura_solo_sensor_horario (id_sensor, horario_utc),
  constraint fk_leitura_solo_sensor foreign key (id_sensor) references sensor (id_sensor),
  constraint ck_leitura_solo_umidade check (umidade_solo between 0 and 1)
);
create table leitura_clima (
  id_leitura_clima int not null auto_increment,
  id_estacao int not null,
  horario_utc datetime not null comment 'hora da leitura, em utc',
  chuva_mm decimal(6,2) null comment 'chuva liquida da hora, em milimetros',
  eto_mm decimal(5,2) null comment 'eto da hora, em milimetros (pode vir negativa de madrugada)',
  primary key (id_leitura_clima),
  unique key uk_leitura_clima_estacao_horario (id_estacao, horario_utc),
  constraint fk_leitura_clima_estacao foreign key (id_estacao) references estacao (id_estacao),
  constraint ck_leitura_clima_chuva check (chuva_mm >= 0)
);
create table clima_diario (
  id_clima_diario int not null auto_increment,
  id_estacao int not null,
  data date not null comment 'dia local da estacao (mst, utc-7)',
  temp_media_c decimal(5,2) null comment 'temperatura media do ar, em graus celsius',
  temp_max_c decimal(5,2) null comment 'temperatura maxima do ar, em graus celsius',
  temp_min_c decimal(5,2) null comment 'temperatura minima do ar, em graus celsius',
  umid_max_pct decimal(5,2) null comment 'umidade relativa maxima do dia, de 0 a 100',
  umid_min_pct decimal(5,2) null comment 'umidade relativa minima do dia, de 0 a 100',
  chuva_mm decimal(6,2) null comment 'chuva do dia, em milimetros',
  eto_mm decimal(5,2) null comment 'evapotranspiracao de referencia do dia, em milimetros',
  primary key (id_clima_diario),
  unique key uk_clima_diario_estacao_data (id_estacao, data),
  constraint fk_clima_diario_estacao foreign key (id_estacao) references estacao (id_estacao),
  constraint ck_clima_diario_umidade check (umid_max_pct between 0 and 100 and umid_min_pct between 0 and 100),
  constraint ck_clima_diario_chuva check (chuva_mm >= 0)
);
create table previsao_quando (
  id_previsao_quando int not null auto_increment,
  id_estacao int not null,
  buscada_em datetime not null comment 'quando a previsao foi baixada, em utc',
  modelo varchar(30) not null comment 'modelo de previsao, ex.: ncep_gefs025',
  inicio_janela_utc datetime not null comment 'inicio da janela de previsao, em utc',
  horas_janela tinyint unsigned not null default 24 comment 'tamanho da janela, em horas',
  primary key (id_previsao_quando),
  unique key uk_previsao_quando (id_estacao, buscada_em, modelo),
  constraint fk_previsao_quando_estacao foreign key (id_estacao) references estacao (id_estacao),
  constraint ck_previsao_quando_horas check (horas_janela > 0)
);
create table previsao_dados (
  id_previsao_dados int not null auto_increment,
  id_previsao_quando int not null,
  cenario tinyint unsigned not null comment '0 = controle, 1 a 30 = membros do ensemble',
  horario_utc datetime not null comment 'fim da hora prevista, em utc',
  chuva_mm decimal(6,2) null comment 'chuva prevista na hora, em milimetros',
  primary key (id_previsao_dados),
  unique key uk_previsao_dados (id_previsao_quando, cenario, horario_utc),
  constraint fk_previsao_dados_quando foreign key (id_previsao_quando) references previsao_quando (id_previsao_quando),
  constraint ck_previsao_dados_chuva check (chuva_mm >= 0)
);
create table estado_solo (
  id_estado_solo tinyint unsigned primary key,
  nome varchar(20) not null unique,
  fracao_max decimal(3,2) null comment 'maior fracao da agua util gasta (dr/taw) do estado; null = sem limite',
  check (fracao_max between 0 and 1)
);
create table parametro_solo (
  id_parametro_solo int not null auto_increment,
  id_estacao int not null,
  vigente_desde datetime not null comment 'a partir de quando estes parametros valem, em utc',
  capacidade_campo decimal(4,3) not null comment 'umidade do solo cheio, m3/m3',
  ponto_murcha decimal(4,3) not null comment 'umidade do solo vazio, m3/m3',
  profundidade_mm smallint unsigned not null comment 'profundidade do perfil, em mm',
  fracao_gatilho decimal(3,2) not null comment 'mad: fracao da agua util gasta que dispara a avaliacao',
  fracao_critica decimal(3,2) not null comment 'nivel critico: fracao da agua util gasta que obriga a regar',
  chuva_minima_mm decimal(5,2) not null comment 'chuva abaixo disso nao conta',
  fator_chuva_efetiva decimal(3,2) not null comment 'parte da chuva acima do minimo que entra no solo',
  corte_cenarios decimal(3,2) not null comment 'fracao minima de cenarios que cobrem para aguardar',
  primary key (id_parametro_solo),
  unique key uk_parametro_solo (id_estacao, vigente_desde),
  constraint fk_parametro_solo_estacao foreign key (id_estacao) references estacao (id_estacao),
  constraint ck_parametro_murcha check (ponto_murcha < capacidade_campo),
  constraint ck_parametro_fracoes check (fracao_gatilho < fracao_critica and fracao_critica <= 1),
  constraint ck_parametro_corte check (corte_cenarios between 0 and 1)
);
create table praga (
  id_praga int not null auto_increment,
  nome_comum varchar(80) not null comment 'nome popular da praga, em portugues',
  nome_cientifico varchar(120) not null comment 'nome cientifico, que identifica a praga sem ambiguidade',
  tipo varchar(10) not null default 'inseto' comment 'inseto, fungo ou outro',
  primary key (id_praga),
  unique key uk_praga_nome_cientifico (nome_cientifico),
  constraint ck_praga_tipo check (tipo in ('inseto', 'fungo', 'outro'))
);
create table observacao_praga (
  id_observacao int not null auto_increment,
  id_estacao int not null,
  id_praga int not null,
  observado_em date not null comment 'dia da visita ao campo',
  estagio varchar(20) not null default 'nao se aplica' comment 'fase de vida contada: ovo, larva, pupa ou adulto',
  quantidade int not null comment 'contagem por amostra padrao do campo; 0 quando a visita nao encontrou a praga',
  origem varchar(10) not null default 'campo' comment 'campo para registro real, simulado para dado de teste',
  nota varchar(200) null comment 'observacao livre do campo',
  registrado_em datetime not null default current_timestamp comment 'quando o registro foi gravado no sistema',
  primary key (id_observacao),
  unique key uk_observacao_praga_visita (id_estacao, id_praga, observado_em, estagio, origem),
  constraint fk_observacao_praga_estacao foreign key (id_estacao) references estacao (id_estacao),
  constraint fk_observacao_praga_praga foreign key (id_praga) references praga (id_praga),
  constraint ck_observacao_praga_quantidade check (quantidade >= 0),
  constraint ck_observacao_praga_estagio check (estagio in ('ovo', 'larva', 'pupa', 'adulto', 'nao se aplica')),
  constraint ck_observacao_praga_origem check (origem in ('campo', 'simulado'))
);
create table avaliacao (
  id_avaliacao int not null auto_increment,
  id_estacao int not null,
  id_parametro_solo int not null,
  id_previsao_quando int null,
  id_estado_solo tinyint unsigned not null,
  avaliado_em datetime not null comment 'quando a regra rodou, em utc',
  umidade_perfil decimal(4,3) not null comment 'media das 3 ultimas horas dos 2 sensores, m3/m3',
  deplecao_mm decimal(6,2) not null comment 'agua ja gasta do solo, mm (dr)',
  gatilho_mm decimal(6,2) not null comment 'alerta de rega, mm (mad)',
  folga_mm decimal(6,2) not null comment 'quanto ainda pode secar ate o nivel critico',
  eto_24h_mm decimal(5,2) not null comment 'evaporacao das ultimas 24 h, mm',
  horas_ate_critico decimal(7,1) null comment 'tempo ate o nivel critico, h; null = sem eto',
  cenarios_total tinyint unsigned not null,
  cenarios_cobrem tinyint unsigned not null,
  recomendacao varchar(10) not null comment 'nao regar, regar ou aguardar',
  motivo varchar(255) not null comment 'explicacao da decisao',
  primary key (id_avaliacao),
  unique key uk_avaliacao_estacao_hora (id_estacao, avaliado_em),
  constraint fk_avaliacao_estacao foreign key (id_estacao) references estacao (id_estacao),
  constraint fk_avaliacao_parametro foreign key (id_parametro_solo) references parametro_solo (id_parametro_solo),
  constraint fk_avaliacao_previsao foreign key (id_previsao_quando) references previsao_quando (id_previsao_quando) on delete set null,
  constraint fk_avaliacao_estado foreign key (id_estado_solo) references estado_solo (id_estado_solo),
  constraint ck_avaliacao_recomendacao check (recomendacao in ('nao regar', 'regar', 'aguardar')),
  constraint ck_avaliacao_cenarios check (cenarios_cobrem <= cenarios_total)
);
