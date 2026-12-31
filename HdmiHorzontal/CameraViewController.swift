import UIKit
import AVFoundation

class CameraViewController: UIViewController {

    private let captureSession = AVCaptureSession()
    private var previewLayer: AVCaptureVideoPreviewLayer?
    private var currentCameraPosition: AVCaptureDevice.Position = .back
    private var isInverted = false

    // Barra de controles discreta (oculta por padrão após 3s)
    private let controlsContainer = UIView()
    private var hideTimer: Timer?

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black

        // Impede o iPhone de apagar a tela durante a transmissão
        UIApplication.shared.isIdleTimerDisabled = true

        setupCamera()
        setupControls()
        setupTapGesture()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        previewLayer?.frame = view.bounds
        updateVideoOrientation()
    }

    // Trava o app apenas na horizontal
    override var supportedInterfaceOrientations: UIInterfaceOrientationMask {
        return .landscape
    }

    // Esconde barra de status (hora, bateria, sinal)
    override var prefersStatusBarHidden: Bool {
        return true
    }

    // Esconde a barra branca inferior (Home Indicator)
    override var prefersHomeIndicatorAutoHidden: Bool {
        return true
    }

    // MARK: - Configuração da Câmera
    private func setupCamera() {
        captureSession.beginConfiguration()
        captureSession.sessionPreset = .hd1920x1080

        guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: currentCameraPosition),
              let input = try? AVCaptureDeviceInput(device: device) else {
            captureSession.commitConfiguration()
            return
        }

        // Remove inputs antigos se estiver trocando de câmera
        captureSession.inputs.forEach { captureSession.removeInput($0) }

        if captureSession.canAddInput(input) {
            captureSession.addInput(input)
        }

        // Trava o FPS em 30fps para manter a fluidez constante no HDMI
        do {
            try device.lockForConfiguration()
            let targetFPS = CMTime(value: 1, timescale: 30)
            if let range = device.activeFormat.videoSupportedFrameRateRanges.first(where: {
                $0.minFrameDuration <= targetFPS && targetFPS <= $0.maxFrameDuration
            }) {
                device.activeVideoMinFrameDuration = targetFPS
                device.activeVideoMaxFrameDuration = targetFPS
            }
            device.unlockForConfiguration()
        } catch {
            print("Erro ao travar FPS: \(error)")
        }

        captureSession.commitConfiguration()

        if previewLayer == nil {
            let layer = AVCaptureVideoPreviewLayer(session: captureSession)
            layer.videoGravity = .resizeAspectFill // Preenche 100% da tela horizontal
            view.layer.insertSublayer(layer, at: 0)
            previewLayer = layer
        }

        updateVideoOrientation()

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            if self?.captureSession.isRunning == false {
                self?.captureSession.startRunning()
            }
        }
    }

    private func updateVideoOrientation() {
        guard let connection = previewLayer?.connection else { return }

        if #available(iOS 17.0, *) {
            // 0 = Landscape Right (padrão), 180 = Landscape Left (invertido)
            let angle: CGFloat = isInverted ? 180 : 0
            if connection.isVideoRotationAngleSupported(angle) {
                connection.videoRotationAngle = angle
            }
        } else {
            if connection.isVideoOrientationSupported {
                connection.videoOrientation = isInverted ? .landscapeLeft : .landscapeRight
            }
        }
    }

    // MARK: - Controles Ocultáveis
    private func setupControls() {
        controlsContainer.backgroundColor = UIColor.black.withAlphaComponent(0.5)
        controlsContainer.layer.cornerRadius = 12
        controlsContainer.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(controlsContainer)

        let rotateButton = UIButton(type: .system)
        rotateButton.setTitle("Girar 180°", for: .normal)
        rotateButton.tintColor = .white
        rotateButton.titleLabel?.font = .boldSystemFont(ofSize: 15)
        rotateButton.addTarget(self, action: #selector(toggleRotation), for: .touchUpInside)

        let switchButton = UIButton(type: .system)
        switchButton.setTitle("Trocar Câmera", for: .normal)
        switchButton.tintColor = .white
        switchButton.titleLabel?.font = .boldSystemFont(ofSize: 15)
        switchButton.addTarget(self, action: #selector(switchCamera), for: .touchUpInside)

        let stack = UIStackView(arrangedSubviews: [rotateButton, switchButton])
        stack.axis = .horizontal
        stack.spacing = 24
        stack.translatesAutoresizingMaskIntoConstraints = false
        controlsContainer.addSubview(stack)

        NSLayoutConstraint.activate([
            controlsContainer.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -20),
            controlsContainer.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            stack.topAnchor.constraint(equalTo: controlsContainer.topAnchor, constant: 10),
            stack.bottomAnchor.constraint(equalTo: controlsContainer.bottomAnchor, constant: -10),
            stack.leadingAnchor.constraint(equalTo: controlsContainer.leadingAnchor, constant: 20),
            stack.trailingAnchor.constraint(equalTo: controlsContainer.trailingAnchor, constant: -20)
        ])

        scheduleHideControls()
    }

    private func setupTapGesture() {
        let tap = UITapGestureRecognizer(target: self, action: #selector(handleTap))
        view.addGestureRecognizer(tap)
    }

    @objc private func handleTap() {
        let isHidden = controlsContainer.alpha == 0
        UIView.animate(withDuration: 0.25) {
            self.controlsContainer.alpha = isHidden ? 1 : 0
        }
        if isHidden {
            scheduleHideControls()
        } else {
            hideTimer?.invalidate()
        }
    }

    private func scheduleHideControls() {
        hideTimer?.invalidate()
        hideTimer = Timer.scheduledTimer(withTimeInterval: 3.0, repeats: false) { [weak self] _ in
            UIView.animate(withDuration: 0.3) {
                self?.controlsContainer.alpha = 0
            }
        }
    }

    @objc private func toggleRotation() {
        isInverted.toggle()
        updateVideoOrientation()
        scheduleHideControls()
    }

    @objc private func switchCamera() {
        currentCameraPosition = (currentCameraPosition == .back) ? .front : .back
        setupCamera()
        scheduleHideControls()
    }
}
