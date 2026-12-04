//
//  ContentView.swift
//  BikersRun
//

import SwiftUI
import SwiftData
import Combine
import CoreMotion

// pantalla principal: muestra el corredor elegido, sus motos y los botones del menu
@MainActor
struct ContentView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \Corredor.nombre) private var corredores: [Corredor]
    // aqui se recuerda que corredor esta elegido aunque se cierre la app
    @AppStorage("corredorElegido") private var elegido = ""
    // numero de la moto que se esta viendo en el menu
    @State private var motoVista = 0
    @State private var motion = CMMotionManager()
    @State private var ultimoAgitado = Date.distantPast
    private let clock = Timer.publish(every: 1.0 / 60.0,
        on: .main, in: .common).autoconnect()

    private var corredor: Corredor? {
        corredores.first { $0.codigo.uuidString == elegido }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 12) {
                Text("BIKERS RUN").font(.largeTitle.bold())
                Image(motos[motoVista].id)
                    .resizable().scaledToFit()
                    .frame(height: 170)
                Text("Moto \(motos[motoVista].nombre) (\(motoVista + 1) de \(motos.count))")
                    .font(.headline)
                Text("Desliza o agita el iPhone a un lado para ver otra moto.")
                    .font(.caption)
                if let corredor {
                    FotoCorredor(foto: corredor.foto, tamano: 70)
                    Text(corredor.nombre).font(.title2)
                    Text("Récord: \(corredor.record) m · Monedas: \(corredor.monedas)")
                    botonMoto(corredor)
                } else {
                    Text("Elige o crea un corredor para poder jugar.")
                        .multilineTextAlignment(.center)
                }
                NavigationLink("Corredores") {
                    CorredoresView()
                }
                .buttonStyle(.bordered)
                Spacer()
            }
            .padding()
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle())
            // aqui se detecta si se desliza la pantalla hacia un lado
            .gesture(DragGesture(minimumDistance: 30)
                .onEnded { value in
                    let lado = value.translation.width
                    guard abs(lado) > abs(value.translation.height) else { return }
                    cambiarMoto(lado < 0 ? 1 : -1)
                })
            .onAppear {
                mostrarMotoElegida()
                // aqui se enciende el sensor solo mientras se ve el menu
                if motion.isDeviceMotionAvailable {
                    motion.deviceMotionUpdateInterval = 1.0 / 60.0
                    motion.startDeviceMotionUpdates()
                }
            }
            .onDisappear { motion.stopDeviceMotionUpdates() }
            .onReceive(clock) { revisarAgitado($0) }
        }
        // aqui va el pie de pantalla, se ve en todas las pantallas del menu
        .safeAreaInset(edge: .bottom) {
            Text("Jesús Zamarripa, Mario Moreno")
                .font(.caption2)
                .opacity(0.6)
        }
    }

    // si ya tiene la moto puede jugar, si no, sale el boton para comprarla
    @ViewBuilder
    private func botonMoto(_ corredor: Corredor) -> some View {
        let moto = motos[motoVista]
        if corredor.tiene(moto) {
            NavigationLink("Jugar") {
                GameView(corredor: corredor)
            }
            .buttonStyle(.borderedProminent)
        } else {
            Button("Comprar por \(moto.precio) monedas") {
                corredor.comprar(moto)
                try? context.save()
            }
            .buttonStyle(.borderedProminent)
            .disabled(corredor.monedas < moto.precio)
            if corredor.monedas < moto.precio {
                Text("Te faltan \(moto.precio - corredor.monedas) monedas.")
                    .font(.caption)
            }
        }
    }

    // al volver al menu se muestra la moto que usa el corredor elegido
    private func mostrarMotoElegida() {
        motoVista = motos.firstIndex { $0.id == corredor?.motoElegida } ?? 0
    }

    // aqui se pasa a la siguiente (1) o a la anterior (-1), y al final da la vuelta
    private func cambiarMoto(_ paso: Int) {
        motoVista = (motoVista + paso + motos.count) % motos.count
        // si el corredor ya la compro, queda elegida para jugar
        if let corredor, corredor.tiene(motos[motoVista]) {
            corredor.motoElegida = motos[motoVista].id
            try? context.save()
        }
    }

    // aqui el acelerometro detecta si se agito el iphone hacia un lado.
    // se espera 1 segundo entre cada agitada para no saltarse varias motos
    private func revisarAgitado(_ ahora: Date) {
        guard motion.isDeviceMotionActive, let data = motion.deviceMotion,
              ahora.timeIntervalSince(ultimoAgitado) > 1 else { return }
        let fuerza = data.userAcceleration.x
        if abs(fuerza) > 1.2 {
            ultimoAgitado = ahora
            // el iphone da un valor negativo cuando se mueve a la derecha
            cambiarMoto(fuerza < 0 ? 1 : -1)
        }
    }
}

#Preview {
    ContentView()
        .modelContainer(for: Corredor.self, inMemory: true)
}
