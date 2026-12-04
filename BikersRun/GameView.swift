//
//  GameView.swift
//  BikersRun
//

import SwiftUI
import SwiftData
import Combine

// pantalla del juego, muy parecida a la de space invaders
struct GameView: View {
    let corredor: Corredor
    @StateObject private var game = GameModel()
    @Environment(\.scenePhase) private var phase
    @Environment(\.modelContext) private var context
    @State private var nuevoRecord = false
    private let clock = Timer.publish(every: 1.0 / 60.0,
        on: .main, in: .common).autoconnect()

    var body: some View {
        VStack(spacing: 10) {
            HStack {
                Text("Distancia: \(Int(game.distancia)) m")
                Spacer()
                Text("Récord: \(corredor.record) m")
            }
            .font(.headline)
            // aqui se elige el control (el giroscopio solo sale si el iphone lo tiene)
            Picker("Control", selection: $game.control) {
                ForEach(Control.allCases, id: \.self) { control in
                    if control != .giroscopio || game.sensorAvailable {
                        Text(control.rawValue).tag(control)
                    }
                }
            }
            .pickerStyle(.segmented)
            Text(textoClaxon)
                .font(.subheadline.bold())
                .foregroundStyle(game.invencible > 0 ? .yellow : .white)
            board
            // el slider solo aparece cuando es el control elegido
            if game.control == .slider {
                Slider(value: $game.motoX, in: 0.1...0.9)
                    .disabled(game.paused || game.gameOver)
            }
            Text(textoControl).font(.caption)
        }
        .padding()
        .navigationTitle(corredor.nombre)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            Button(game.paused ? "Continuar" : "Pausa") {
                if game.paused { game.continuar() } else { game.pausar() }
            }
            .disabled(game.gameOver)
        }
        .onAppear { if phase == .active { game.start() } }
        .onDisappear { game.stop() }
        .onChange(of: phase) { _, newPhase in
            if newPhase == .active { game.start() }
            else {
                // al salir de la app se queda en pausa para no chocar al volver
                game.pausar()
                game.stop()
            }
        }
        .onReceive(clock) { game.tick($0) }
        .onChange(of: game.gameOver) { _, terminado in
            if terminado { guardarRecord() }
        }
    }

    private var textoClaxon: String {
        if game.invencible > 0 {
            return "¡Invencible! \(Int(game.invencible.rounded(.up))) s"
        }
        if game.recarga > 0 {
            return "Claxon listo en \(Int(game.recarga.rounded(.up))) s"
        }
        return "Claxon listo: toca dos veces la carretera"
    }
    private var textoControl: String {
        switch game.control {
        case .tactil: return "Mantén presionado el lado izquierdo o derecho."
        case .giroscopio: return "Inclina el iPhone. Inclinación: \(Int(game.inclinacion))°"
        case .slider: return "Mueve el slider para mover la moto."
        }
    }
    // se gana 1 moneda por cada 10 metros
    private var monedasGanadas: Int { Int(game.distancia) / 10 }

    // aqui se guardan las monedas ganadas y el record si lo supero
    private func guardarRecord() {
        let metros = Int(game.distancia)
        corredor.monedas += monedasGanadas
        if metros > corredor.record {
            corredor.record = metros
            nuevoRecord = true
        }
        try? context.save()
    }

    private var board: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            ZStack {
                // la carretera con sus lineas
                Color(white: 0.25)
                ForEach([CGFloat(0.35), 0.65], id: \.self) { linea in
                    Rectangle()
                        .fill(Color.white.opacity(0.5))
                        .frame(width: 3, height: h)
                        .position(x: linea * w, y: h / 2)
                }
                ForEach(game.carros) { carro in
                    Image(carro.imagen)
                        .resizable().scaledToFit()
                        .frame(width: w * 0.16, height: h * 0.14)
                        .position(x: carro.x * w, y: carro.y * h)
                }
                // la moto parpadea y brilla mientras es invencible
                Image(corredor.motoElegida)
                    .resizable().scaledToFit()
                    .frame(width: w * 0.22, height: h * 0.16)
                    .opacity(Int(game.invencible * 6) % 2 == 1 ? 0.4 : 1)
                    .shadow(color: game.invencible > 0 ? .yellow : .clear, radius: 10)
                    .position(x: game.motoX * w, y: h * 0.85)
            }
            .clipped()
            .contentShape(Rectangle())
            // aqui se detecta si se presiona el lado izquierdo o derecho de la pantalla
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { value in
                    game.direccion = value.location.x < w / 2 ? -1 : 1
                }
                .onEnded { _ in
                    game.direccion = 0
                })
            // aqui el doble tap toca el claxon, funciona junto con el gesto de arriba
            .simultaneousGesture(TapGesture(count: 2)
                .onEnded { game.tocarClaxon() })
            .overlay {
                if game.paused {
                    VStack(spacing: 12) {
                        Text("En pausa").font(.largeTitle.bold())
                        Button("Continuar") { game.continuar() }
                            .buttonStyle(.borderedProminent)
                    }
                    .padding()
                    .background(Color.black.opacity(0.8))
                    .cornerRadius(12)
                }
                if game.gameOver {
                    VStack(spacing: 12) {
                        Text("GAME OVER").font(.largeTitle.bold())
                        Text("Distancia conducida: \(Int(game.distancia)) m")
                        Text("Ganaste \(monedasGanadas) monedas")
                        if nuevoRecord {
                            Text("¡Nuevo récord!").foregroundStyle(.yellow)
                        }
                        Button("Reiniciar") {
                            nuevoRecord = false
                            game.reset()
                        }
                        .buttonStyle(.borderedProminent)
                    }
                    .padding()
                    .background(Color.black.opacity(0.8))
                    .cornerRadius(12)
                }
            }
        }
    }
}
