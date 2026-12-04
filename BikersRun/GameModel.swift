//
//  GameModel.swift
//  BikersRun
//

import SwiftUI
import Combine
import CoreMotion
import AVFoundation

// aqui se guardan los datos de cada carro que va bajando
struct Carro: Identifiable {
    let id = UUID()
    var x: CGFloat
    var y: CGFloat
    let imagen: String
}

// las tres formas de mover la moto
enum Control: String, CaseIterable {
    case tactil = "Táctil"
    case giroscopio = "Giroscopio"
    case slider = "Slider"
}

@MainActor
final class GameModel: ObservableObject {
    @Published var motoX: CGFloat = 0.5
    @Published var carros: [Carro] = []
    @Published var distancia: Double = 0
    @Published var gameOver = false
    @Published var paused = false
    @Published var sensorAvailable = false
    @Published var inclinacion: Double = 0
    // segundos que quedan de invencibilidad y segundos para poder usar el claxon
    @Published var invencible: Double = 0
    @Published var recarga: Double = 20
    // aqui se guarda el control elegido cada vez que cambia
    @Published var control: Control = .tactil {
        didSet {
            UserDefaults.standard.set(control.rawValue, forKey: "control")
            direccion = 0
        }
    }
    // -1 = izquierda, 0 = quieto, 1 = derecha (lo cambian los toques en los lados)
    var direccion: CGFloat = 0
    private let motion = CMMotionManager()
    // aqui van los reproductores de sonidoMoto.mp3 y claxon.mp3
    private var motor: AVAudioPlayer?
    private var claxon: AVAudioPlayer?
    private var active = false
    private var lastTime: Date?
    private var tiempoCarro: Double = 0
    private let imagenes = ["carroAzul", "carroRojo", "carroVerde"]
    private let tiempoInvencible: Double = 10
    private let tiempoRecarga: Double = 20

    // al abrir el juego se usa el ultimo control que se eligio
    init() {
        let guardado = UserDefaults.standard.string(forKey: "control") ?? ""
        control = Control(rawValue: guardado) ?? .tactil
    }

    // la velocidad sube poco a poco con la distancia, con un limite
    var velocidad: CGFloat {
        min(0.9, 0.35 + CGFloat(distancia) / 3000)
    }

    func start() {
        active = true
        lastTime = nil
        // aqui se enciende el giroscopio (device motion) si el iphone lo tiene
        sensorAvailable = motion.isDeviceMotionAvailable
        if sensorAvailable && !motion.isDeviceMotionActive {
            motion.deviceMotionUpdateInterval = 1.0 / 60.0
            motion.startDeviceMotionUpdates()
        }
        if !sensorAvailable && control == .giroscopio { control = .tactil }
        // aqui se enciende el sensor de proximidad (el que esta junto a la bocina)
        UIDevice.current.isProximityMonitoringEnabled = true
        // con el giroscopio no se toca la pantalla, asi evitamos que se apague sola
        UIApplication.shared.isIdleTimerDisabled = true
        prepararSonido()
        if !gameOver && !paused { motor?.play() }
    }
    func stop() {
        active = false
        lastTime = nil
        direccion = 0
        motion.stopDeviceMotionUpdates()
        UIDevice.current.isProximityMonitoringEnabled = false
        UIApplication.shared.isIdleTimerDisabled = false
        motor?.pause()
        claxon?.pause()
    }
    // aqui se cargan los dos sonidos, el de la moto se repite sin fin
    private func prepararSonido() {
        guard motor == nil else { return }
        // .playback hace que suene aunque el iphone este en modo silencio
        try? AVAudioSession.sharedInstance().setCategory(.playback, options: .mixWithOthers)
        try? AVAudioSession.sharedInstance().setActive(true)
        motor = cargarSonido("sonidoMoto")
        motor?.numberOfLoops = -1
        motor?.volume = 0.5
        claxon = cargarSonido("claxon")
    }
    private func cargarSonido(_ nombre: String) -> AVAudioPlayer? {
        guard let url = Bundle.main.url(forResource: nombre, withExtension: "mp3"),
              let sonido = try? AVAudioPlayer(contentsOf: url)
        else {
            print("no se pudo cargar \(nombre).mp3")
            return nil
        }
        sonido.prepareToPlay()
        return sonido
    }
    func move(to x: CGFloat) {
        guard active, !paused, !gameOver else { return }
        motoX = min(0.9, max(0.1, x))
    }
    func pausar() {
        guard !paused, !gameOver else { return }
        paused = true
        direccion = 0
        motor?.pause()
        claxon?.pause()
    }
    func continuar() {
        paused = false
        lastTime = nil
        if active { motor?.play() }
    }
    // aqui el doble tap toca el claxon y da 10 segundos de invencibilidad
    func tocarClaxon() {
        guard active, !paused, !gameOver, invencible == 0, recarga == 0 else { return }
        invencible = tiempoInvencible
        claxon?.currentTime = 0
        claxon?.play()
        UIImpactFeedbackGenerator(style: .heavy).impactOccurred()
    }
    func reset() {
        motoX = 0.5
        carros = []
        distancia = 0
        gameOver = false
        paused = false
        invencible = 0
        recarga = tiempoRecarga
        direccion = 0
        tiempoCarro = 0
        lastTime = nil
        // al reiniciar vuelve a sonar la moto
        if active { motor?.play() }
    }
    func tick(_ now: Date) {
        guard active, !paused, !gameOver else {
            lastTime = nil
            return
        }
        // si se tapa el sensor de proximidad (ej. al guardar el iphone) se pausa solo
        if UIDevice.current.proximityState {
            pausar()
            return
        }
        let elapsed = now.timeIntervalSince(lastTime ?? now)
        let dt = CGFloat(min(0.05, max(0, elapsed)))
        lastTime = now

        // aqui el giroscopio da la inclinacion (roll) del iphone y con eso se mueve la moto
        if let data = motion.deviceMotion {
            inclinacion = data.attitude.roll * 180 / .pi
            if control == .giroscopio {
                move(to: 0.5 + CGFloat(data.attitude.roll) * 1.2)
            }
        }
        // con el tactil se mueve segun el lado presionado (el slider cambia motoX directo)
        if control == .tactil {
            move(to: motoX + direccion * 0.9 * dt)
        }

        // aqui se suma la distancia recorrida en metros
        distancia += Double(velocidad * dt) * 100

        // aqui se genera un carro nuevo en cualquier parte de la carretera.
        // 1 de cada 3 sale justo frente a la moto, asi no hay lugares seguros
        tiempoCarro -= Double(dt)
        if tiempoCarro <= 0 {
            let frenteALaMoto = Int.random(in: 1...3) == 1
            carros.append(Carro(x: frenteALaMoto ? motoX : CGFloat.random(in: 0.1...0.9),
                                y: -0.1,
                                imagen: imagenes.randomElement() ?? "carroRojo"))
            tiempoCarro = Double.random(in: 0.7...1.3)
        }

        // los carros bajan y se borran cuando salen de la pantalla
        for i in carros.indices {
            carros[i].y += velocidad * dt
        }
        carros.removeAll { $0.y > 1.1 }

        // aqui se revisa si la moto choca con algun carro
        let moto = CGRect(x: motoX - 0.04, y: 0.81, width: 0.08, height: 0.08)
        let choca = carros.contains { carro in
            moto.intersects(CGRect(x: carro.x - 0.05, y: carro.y - 0.06,
                                   width: 0.10, height: 0.12))
        }

        if invencible > 0 {
            invencible = max(0, invencible - Double(dt))
            if invencible == 0 {
                // si se acaba encima de un carro, se espera a que termine de pasar
                if choca { invencible = 0.01 } else { recarga = tiempoRecarga }
            }
        } else {
            recarga = max(0, recarga - Double(dt))
            if choca { chocar() }
        }
    }
    // al chocar se apaga la moto y el iphone vibra
    private func chocar() {
        gameOver = true
        direccion = 0
        motor?.stop()
        motor?.currentTime = 0
        UINotificationFeedbackGenerator().notificationOccurred(.error)
    }
}
