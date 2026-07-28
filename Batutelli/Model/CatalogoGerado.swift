//  CatalogoGerado.swift
//  Batutelli Mobile
//
//  ARQUIVO GERADO AUTOMATICAMENTE — não edite à mão.
//  Origem: Tools/gerar_samples.py  (rode `python3 Tools/gerar_samples.py`)
//
//  Este catálogo e os arquivos .wav em Samples/ saem da mesma tabela,
//  então nome de arquivo e entrada de catálogo não podem divergir.

import Foundation

extension CatalogoDeSamples {

    /// As 10 tracks do Batutelli Mobile, cada uma com 5 sons pré-carregados.
    /// Códigos, nomes e cores vêm da versão VST3/AU.
    static let faixasPadrao: [FaixaCatalogo] = [

        FaixaCatalogo(
            id: "bd1",
            codigo: "BD1",
            nome: "BUMBO 1",
            indice: 0,
            cor: 0xEB4F98,
            sons: [
                SomCatalogo(id: "redondo", rotulo: "Redondo", arquivo: "bd1_redondo"),
                SomCatalogo(id: "seco", rotulo: "Seco", arquivo: "bd1_seco"),
                SomCatalogo(id: "sub", rotulo: "Sub", arquivo: "bd1_sub"),
                SomCatalogo(id: "estalado", rotulo: "Estalado", arquivo: "bd1_estalado"),
                SomCatalogo(id: "vintage", rotulo: "Vintage", arquivo: "bd1_vintage"),
            ]
        ),
        FaixaCatalogo(
            id: "bd2",
            codigo: "BD2",
            nome: "BUMBO 2",
            indice: 1,
            cor: 0xED74B3,
            sons: [
                SomCatalogo(id: "curto", rotulo: "Curto", arquivo: "bd2_curto"),
                SomCatalogo(id: "fantasma", rotulo: "Fantasma", arquivo: "bd2_fantasma"),
                SomCatalogo(id: "distorcido", rotulo: "Distorcido", arquivo: "bd2_distorcido"),
                SomCatalogo(id: "alto", rotulo: "Alto", arquivo: "bd2_alto"),
                SomCatalogo(id: "clique", rotulo: "Clique", arquivo: "bd2_clique"),
            ]
        ),
        FaixaCatalogo(
            id: "sd",
            codigo: "SD",
            nome: "CAIXA",
            indice: 2,
            cor: 0xEE8139,
            sons: [
                SomCatalogo(id: "classica", rotulo: "Clássica", arquivo: "sd_classica"),
                SomCatalogo(id: "aguda", rotulo: "Aguda", arquivo: "sd_aguda"),
                SomCatalogo(id: "gorda", rotulo: "Gorda", arquivo: "sd_gorda"),
                SomCatalogo(id: "rimshot", rotulo: "Rimshot", arquivo: "sd_rimshot"),
                SomCatalogo(id: "lofi", rotulo: "Lo-Fi", arquivo: "sd_lofi"),
            ]
        ),
        FaixaCatalogo(
            id: "cp",
            codigo: "CP",
            nome: "PALMA",
            indice: 3,
            cor: 0xF8D45D,
            sons: [
                SomCatalogo(id: "simples", rotulo: "Simples", arquivo: "cp_simples"),
                SomCatalogo(id: "dupla", rotulo: "Dupla", arquivo: "cp_dupla"),
                SomCatalogo(id: "larga", rotulo: "Larga", arquivo: "cp_larga"),
                SomCatalogo(id: "seca", rotulo: "Seca", arquivo: "cp_seca"),
                SomCatalogo(id: "ambiente", rotulo: "Ambiente", arquivo: "cp_ambiente"),
            ]
        ),
        FaixaCatalogo(
            id: "ch",
            codigo: "CH",
            nome: "CHIMBAL FECH",
            indice: 4,
            cor: 0x915FF6,
            sons: [
                SomCatalogo(id: "curto", rotulo: "Curto", arquivo: "ch_curto"),
                SomCatalogo(id: "apertado", rotulo: "Apertado", arquivo: "ch_apertado"),
                SomCatalogo(id: "metalico", rotulo: "Metálico", arquivo: "ch_metalico"),
                SomCatalogo(id: "suave", rotulo: "Suave", arquivo: "ch_suave"),
                SomCatalogo(id: "sujo", rotulo: "Sujo", arquivo: "ch_sujo"),
            ]
        ),
        FaixaCatalogo(
            id: "oh",
            codigo: "OH",
            nome: "CHIMBAL ABER",
            indice: 5,
            cor: 0xB28EF8,
            sons: [
                SomCatalogo(id: "longo", rotulo: "Longo", arquivo: "oh_longo"),
                SomCatalogo(id: "medio", rotulo: "Médio", arquivo: "oh_medio"),
                SomCatalogo(id: "brilhante", rotulo: "Brilhante", arquivo: "oh_brilhante"),
                SomCatalogo(id: "escuro", rotulo: "Escuro", arquivo: "oh_escuro"),
                SomCatalogo(id: "meio", rotulo: "Meio", arquivo: "oh_meio"),
            ]
        ),
        FaixaCatalogo(
            id: "tt",
            codigo: "TT",
            nome: "TOM",
            indice: 6,
            cor: 0xE24C3C,
            sons: [
                SomCatalogo(id: "grave", rotulo: "Grave", arquivo: "tt_grave"),
                SomCatalogo(id: "medio", rotulo: "Médio", arquivo: "tt_medio"),
                SomCatalogo(id: "agudo", rotulo: "Agudo", arquivo: "tt_agudo"),
                SomCatalogo(id: "surdo", rotulo: "Surdo", arquivo: "tt_surdo"),
                SomCatalogo(id: "sintetico", rotulo: "Sintético", arquivo: "tt_sintetico"),
            ]
        ),
        FaixaCatalogo(
            id: "rs",
            codigo: "RS",
            nome: "ARO",
            indice: 7,
            cor: 0x5C8AF7,
            sons: [
                SomCatalogo(id: "rimshot", rotulo: "Rimshot", arquivo: "rs_rimshot"),
                SomCatalogo(id: "clave", rotulo: "Clave", arquivo: "rs_clave"),
                SomCatalogo(id: "bloco", rotulo: "Bloco", arquivo: "rs_bloco"),
                SomCatalogo(id: "cruzado", rotulo: "Cruzado", arquivo: "rs_cruzado"),
                SomCatalogo(id: "metal", rotulo: "Metal", arquivo: "rs_metal"),
            ]
        ),
        FaixaCatalogo(
            id: "pc",
            codigo: "PC",
            nome: "PERCUSSAO",
            indice: 8,
            cor: 0x71E5EE,
            sons: [
                SomCatalogo(id: "cowbell", rotulo: "Cowbell", arquivo: "pc_cowbell"),
                SomCatalogo(id: "agogo", rotulo: "Agogô", arquivo: "pc_agogo"),
                SomCatalogo(id: "chocalho", rotulo: "Chocalho", arquivo: "pc_chocalho"),
                SomCatalogo(id: "conga", rotulo: "Conga", arquivo: "pc_conga"),
                SomCatalogo(id: "tamborim", rotulo: "Tamborim", arquivo: "pc_tamborim"),
            ]
        ),
        FaixaCatalogo(
            id: "lp",
            codigo: "LP",
            nome: "TEXTURA",
            indice: 9,
            cor: 0x84E059,
            sons: [
                SomCatalogo(id: "vinil", rotulo: "Vinil", arquivo: "lp_vinil"),
                SomCatalogo(id: "reverso", rotulo: "Reverso", arquivo: "lp_reverso"),
                SomCatalogo(id: "subida", rotulo: "Subida", arquivo: "lp_subida"),
                SomCatalogo(id: "ruido", rotulo: "Ruído", arquivo: "lp_ruido"),
                SomCatalogo(id: "impacto", rotulo: "Impacto", arquivo: "lp_impacto"),
            ]
        ),
    ]
}
