//  GrooveGaryMobileApp.swift
//  GrooveGary Mobile
//
//  Sampler/caixa de ritmo autônomo para iPhone, derivado do GrooveGary de
//  desktop. A diferença de conceito está na origem dos sons: aqui o kit já
//  vem embutido e a faixa escolhe entre 5 amostras pré-carregadas, em vez de
//  o usuário apontar um arquivo por faixa.

import SwiftUI

@main
struct GrooveGaryMobileApp: App {
    var body: some Scene {
        WindowGroup {
            TelaPrincipal()
        }
    }
}
