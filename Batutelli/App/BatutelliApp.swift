//  BatutelliApp.swift
//  Batutelli Mobile
//
//  Caixa de ritmo autônoma para iPhone, derivada do Batutelli VST3/AU da 294
//  Records — as mesmas 10 tracks, o mesmo painel ALEATORIO / GERAR / EVOLUIR.
//
//  A diferença de conceito está na origem dos sons: no plugin cada linha
//  recebe um arquivo arrastado do Finder; aqui o kit já vem embutido e a track
//  escolhe entre 5 amostras pré-carregadas.

import SwiftUI

@main
struct BatutelliApp: App {
    var body: some Scene {
        WindowGroup {
            TelaPrincipal()
        }
    }
}
