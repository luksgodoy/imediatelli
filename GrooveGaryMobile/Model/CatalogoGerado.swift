//  CatalogoGerado.swift
//  GrooveGary Mobile
//
//  ARQUIVO GERADO AUTOMATICAMENTE — não edite à mão.
//  Origem: Tools/gerar_samples.py  (rode `python3 Tools/gerar_samples.py`)
//
//  Este catálogo e os arquivos .wav em Samples/ saem da mesma tabela,
//  então nome de arquivo e entrada de catálogo não podem divergir.

import Foundation

extension CatalogoDeSamples {

    /// As 8 faixas do GrooveGary Mobile, cada uma com 5 sons pré-carregados.
    static let faixasPadrao: [FaixaCatalogo] = [

        FaixaCatalogo(
            id: "bumbo",
            nome: "Bumbo",
            indice: 0,
            cor: .lime,
            sons: [
                SomCatalogo(id: "redondo", rotulo: "Redondo", arquivo: "bumbo_redondo"),
                SomCatalogo(id: "seco", rotulo: "Seco", arquivo: "bumbo_seco"),
                SomCatalogo(id: "sub", rotulo: "Sub", arquivo: "bumbo_sub"),
                SomCatalogo(id: "estalado", rotulo: "Estalado", arquivo: "bumbo_estalado"),
                SomCatalogo(id: "vintage", rotulo: "Vintage", arquivo: "bumbo_vintage"),
            ]
        ),
        FaixaCatalogo(
            id: "caixa",
            nome: "Caixa",
            indice: 1,
            cor: .mint,
            sons: [
                SomCatalogo(id: "classica", rotulo: "Clássica", arquivo: "caixa_classica"),
                SomCatalogo(id: "aguda", rotulo: "Aguda", arquivo: "caixa_aguda"),
                SomCatalogo(id: "gorda", rotulo: "Gorda", arquivo: "caixa_gorda"),
                SomCatalogo(id: "rimshot", rotulo: "Rimshot", arquivo: "caixa_rimshot"),
                SomCatalogo(id: "lofi", rotulo: "Lo-Fi", arquivo: "caixa_lofi"),
            ]
        ),
        FaixaCatalogo(
            id: "chimbal_fechado",
            nome: "Chimbal Fechado",
            indice: 2,
            cor: .lime,
            sons: [
                SomCatalogo(id: "curto", rotulo: "Curto", arquivo: "chimbal_fechado_curto"),
                SomCatalogo(id: "apertado", rotulo: "Apertado", arquivo: "chimbal_fechado_apertado"),
                SomCatalogo(id: "metalico", rotulo: "Metálico", arquivo: "chimbal_fechado_metalico"),
                SomCatalogo(id: "suave", rotulo: "Suave", arquivo: "chimbal_fechado_suave"),
                SomCatalogo(id: "sujo", rotulo: "Sujo", arquivo: "chimbal_fechado_sujo"),
            ]
        ),
        FaixaCatalogo(
            id: "chimbal_aberto",
            nome: "Chimbal Aberto",
            indice: 3,
            cor: .mint,
            sons: [
                SomCatalogo(id: "longo", rotulo: "Longo", arquivo: "chimbal_aberto_longo"),
                SomCatalogo(id: "medio", rotulo: "Médio", arquivo: "chimbal_aberto_medio"),
                SomCatalogo(id: "brilhante", rotulo: "Brilhante", arquivo: "chimbal_aberto_brilhante"),
                SomCatalogo(id: "escuro", rotulo: "Escuro", arquivo: "chimbal_aberto_escuro"),
                SomCatalogo(id: "meio", rotulo: "Meio Aberto", arquivo: "chimbal_aberto_meio"),
            ]
        ),
        FaixaCatalogo(
            id: "palma",
            nome: "Palma",
            indice: 4,
            cor: .lime,
            sons: [
                SomCatalogo(id: "simples", rotulo: "Simples", arquivo: "palma_simples"),
                SomCatalogo(id: "dupla", rotulo: "Dupla", arquivo: "palma_dupla"),
                SomCatalogo(id: "larga", rotulo: "Larga", arquivo: "palma_larga"),
                SomCatalogo(id: "seca", rotulo: "Seca", arquivo: "palma_seca"),
                SomCatalogo(id: "ambiente", rotulo: "Ambiente", arquivo: "palma_ambiente"),
            ]
        ),
        FaixaCatalogo(
            id: "tom",
            nome: "Tom",
            indice: 5,
            cor: .mint,
            sons: [
                SomCatalogo(id: "grave", rotulo: "Grave", arquivo: "tom_grave"),
                SomCatalogo(id: "medio", rotulo: "Médio", arquivo: "tom_medio"),
                SomCatalogo(id: "agudo", rotulo: "Agudo", arquivo: "tom_agudo"),
                SomCatalogo(id: "surdo", rotulo: "Surdo", arquivo: "tom_surdo"),
                SomCatalogo(id: "sintetico", rotulo: "Sintético", arquivo: "tom_sintetico"),
            ]
        ),
        FaixaCatalogo(
            id: "percussao",
            nome: "Percussão",
            indice: 6,
            cor: .lime,
            sons: [
                SomCatalogo(id: "cowbell", rotulo: "Cowbell", arquivo: "percussao_cowbell"),
                SomCatalogo(id: "clave", rotulo: "Clave", arquivo: "percussao_clave"),
                SomCatalogo(id: "rim", rotulo: "Rim", arquivo: "percussao_rim"),
                SomCatalogo(id: "shaker", rotulo: "Shaker", arquivo: "percussao_shaker"),
                SomCatalogo(id: "bloco", rotulo: "Bloco", arquivo: "percussao_bloco"),
            ]
        ),
        FaixaCatalogo(
            id: "prato",
            nome: "Prato",
            indice: 7,
            cor: .mint,
            sons: [
                SomCatalogo(id: "crash", rotulo: "Crash", arquivo: "prato_crash"),
                SomCatalogo(id: "ride", rotulo: "Ride", arquivo: "prato_ride"),
                SomCatalogo(id: "splash", rotulo: "Splash", arquivo: "prato_splash"),
                SomCatalogo(id: "china", rotulo: "China", arquivo: "prato_china"),
                SomCatalogo(id: "reverso", rotulo: "Reverso", arquivo: "prato_reverso"),
            ]
        ),
    ]
}
