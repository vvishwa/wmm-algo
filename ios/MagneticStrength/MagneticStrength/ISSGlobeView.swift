import SceneKit
import SwiftUI
import UIKit

/// Globe of Earth with this iPhone, the ISS, and the chosen angle from vertical.
/// Swipe to turn the globe. Pinch to move closer or farther.
struct ISSGlobePanel: View {
    let observerLatitude: Double?
    let observerLongitude: Double?
    let issLatitude: Double?
    let issLongitude: Double?
    let issAltitudeKm: Double?
    let elevation: Double?
    let limitDegrees: Int
    let above: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ISSGlobeRepresentable(
                observerLatitude: observerLatitude,
                observerLongitude: observerLongitude,
                issLatitude: issLatitude,
                issLongitude: issLongitude,
                limitDegrees: limitDegrees,
                above: above
            )
            .frame(height: 320)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .accessibilityLabel(caption)
            Text(caption)
                .font(.system(size: 13))
                .foregroundStyle(Color(red: 92 / 255, green: 86 / 255, blue: 76 / 255))
                .fixedSize(horizontal: false, vertical: true)
            Text("Swipe to turn Earth. Pinch to move closer. The ISS height is enlarged so the angle is easy to see.")
                .font(.system(size: 12))
                .foregroundStyle(Color(red: 92 / 255, green: 86 / 255, blue: 76 / 255))
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.top, 10)
    }

    private var caption: String {
        guard let elevation else {
            return "The globe waits for this iPhone’s location and the ISS position. The cone is \(limitDegrees)° from vertical."
        }
        let fromVertical = String(format: "%.1f", ISSGeometry.degreesFromVertical(elevationDegrees: elevation))
        let height = issAltitudeKm.map { String(format: "%.0f", $0) } ?? "—"
        return "ISS is \(fromVertical)° from vertical, \(height) km up. The cone is the control, \(limitDegrees)° from vertical."
    }
}

private struct ISSGlobeRepresentable: UIViewRepresentable {
    var observerLatitude: Double?
    var observerLongitude: Double?
    var issLatitude: Double?
    var issLongitude: Double?
    var limitDegrees: Int
    var above: Bool

    func makeCoordinator() -> ISSGlobeController {
        ISSGlobeController()
    }

    func makeUIView(context: Context) -> SCNView {
        let view = SCNView()
        view.scene = context.coordinator.scene
        view.backgroundColor = UIColor(red: 18 / 255, green: 28 / 255, blue: 42 / 255, alpha: 1)
        view.antialiasingMode = .multisampling4X
        view.isPlaying = true
        view.allowsCameraControl = false
        let pan = UIPanGestureRecognizer(target: context.coordinator, action: #selector(ISSGlobeController.handlePan(_:)))
        let pinch = UIPinchGestureRecognizer(target: context.coordinator, action: #selector(ISSGlobeController.handlePinch(_:)))
        view.addGestureRecognizer(pan)
        view.addGestureRecognizer(pinch)
        return view
    }

    func updateUIView(_ uiView: SCNView, context: Context) {
        context.coordinator.update(
            observerLatitude: observerLatitude,
            observerLongitude: observerLongitude,
            issLatitude: issLatitude,
            issLongitude: issLongitude,
            limitDegrees: limitDegrees,
            above: above
        )
    }
}

private final class ISSGlobeController: NSObject {
    let scene = SCNScene()
    private let globe = SCNNode()
    private let cameraNode = SCNNode()
    private var yaw: Float = 0
    private var pitch: Float = 0.15
    private var cameraDistance: Float = 3.4
    private var didFaceObserver = false

    override init() {
        super.init()
        scene.background.contents = UIColor(red: 18 / 255, green: 28 / 255, blue: 42 / 255, alpha: 1)

        let earth = SCNNode(geometry: EarthMesh.geometry())
        earth.name = "earth"
        globe.addChildNode(earth)

        let atmosphere = SCNSphere(radius: 1.035)
        atmosphere.segmentCount = 48
        let air = SCNMaterial()
        air.diffuse.contents = UIColor(red: 0.45, green: 0.72, blue: 0.95, alpha: 0.16)
        air.emission.contents = UIColor(red: 0.25, green: 0.5, blue: 0.8, alpha: 0.12)
        air.transparency = 0.35
        air.writesToDepthBuffer = false
        atmosphere.materials = [air]
        globe.addChildNode(SCNNode(geometry: atmosphere))

        scene.rootNode.addChildNode(globe)

        let camera = SCNCamera()
        camera.fieldOfView = 42
        camera.zNear = 0.1
        camera.zFar = 20
        cameraNode.camera = camera
        scene.rootNode.addChildNode(cameraNode)

        let sun = SCNNode()
        sun.light = SCNLight()
        sun.light?.type = .directional
        sun.light?.intensity = 900
        sun.eulerAngles = SCNVector3(-0.6, 0.7, 0)
        scene.rootNode.addChildNode(sun)

        let fill = SCNNode()
        fill.light = SCNLight()
        fill.light?.type = .ambient
        fill.light?.intensity = 280
        fill.light?.color = UIColor(white: 0.75, alpha: 1)
        scene.rootNode.addChildNode(fill)

        applyCamera()
        applyRotation()
    }

    func update(
        observerLatitude: Double?,
        observerLongitude: Double?,
        issLatitude: Double?,
        issLongitude: Double?,
        limitDegrees: Int,
        above: Bool
    ) {
        globe.childNode(withName: "markers", recursively: false)?.removeFromParentNode()
        let markers = SCNNode()
        markers.name = "markers"

        if let observerLatitude, let observerLongitude {
            let you = EarthMesh.point(latitude: observerLatitude, longitude: observerLongitude, radius: 1.012)
            markers.addChildNode(marker(at: you, radius: 0.028, color: UIColor(red: 0.95, green: 0.78, blue: 0.32, alpha: 1), name: "You"))
            markers.addChildNode(label("You", at: EarthMesh.point(latitude: observerLatitude, longitude: observerLongitude, radius: 1.16)))

            let up = EarthMesh.point(latitude: observerLatitude, longitude: observerLongitude, radius: 1)
            markers.addChildNode(line(from: up, to: EarthMesh.point(latitude: observerLatitude, longitude: observerLongitude, radius: 1.42), color: UIColor(white: 0.9, alpha: 0.85)))
            markers.addChildNode(cone(at: observerLatitude, longitude: observerLongitude, limitDegrees: limitDegrees))

            if !didFaceObserver {
                face(latitude: observerLatitude, longitude: observerLongitude)
                didFaceObserver = true
            }
        }

        if let issLatitude, let issLongitude {
            // Height is enlarged so the station and the angle read clearly above the globe.
            let issRadius: Float = 1.34
            let iss = EarthMesh.point(latitude: issLatitude, longitude: issLongitude, radius: issRadius)
            let color = above
                ? UIColor(red: 0.95, green: 0.45, blue: 0.28, alpha: 1)
                : UIColor(white: 0.95, alpha: 1)
            markers.addChildNode(marker(at: iss, radius: 0.034, color: color, name: "ISS"))
            markers.addChildNode(label("ISS", at: EarthMesh.point(latitude: issLatitude, longitude: issLongitude, radius: 1.48)))
            let under = EarthMesh.point(latitude: issLatitude, longitude: issLongitude, radius: 1.012)
            markers.addChildNode(marker(at: under, radius: 0.016, color: color, name: "under"))
            markers.addChildNode(line(from: under, to: iss, color: color.withAlphaComponent(0.8)))

            if let observerLatitude, let observerLongitude {
                let you = EarthMesh.point(latitude: observerLatitude, longitude: observerLongitude, radius: 1.012)
                markers.addChildNode(line(from: you, to: iss, color: above ? color : UIColor(white: 0.75, alpha: 0.9)))
            }
        }

        globe.addChildNode(markers)
    }

    @objc func handlePan(_ gesture: UIPanGestureRecognizer) {
        let translation = gesture.translation(in: gesture.view)
        yaw += Float(translation.x) * 0.008
        pitch += Float(translation.y) * 0.008
        pitch = min(max(pitch, -1.2), 1.2)
        gesture.setTranslation(.zero, in: gesture.view)
        applyRotation()
    }

    @objc func handlePinch(_ gesture: UIPinchGestureRecognizer) {
        cameraDistance /= Float(gesture.scale)
        cameraDistance = min(max(cameraDistance, 2.3), 5.2)
        gesture.scale = 1
        applyCamera()
    }

    private func face(latitude: Double, longitude: Double) {
        let point = EarthMesh.point(latitude: latitude, longitude: longitude, radius: 1)
        yaw = atan2(point.x, point.z)
        pitch = -asin(max(-1, min(1, point.y)))
        applyRotation()
    }

    private func applyRotation() {
        globe.eulerAngles = SCNVector3(pitch, yaw, 0)
    }

    private func applyCamera() {
        cameraNode.position = SCNVector3(0, 0, cameraDistance)
        cameraNode.look(at: SCNVector3(0, 0, 0))
    }

    private func marker(at position: SCNVector3, radius: CGFloat, color: UIColor, name: String) -> SCNNode {
        let sphere = SCNSphere(radius: radius)
        sphere.segmentCount = 16
        let material = SCNMaterial()
        material.diffuse.contents = color
        material.emission.contents = color
        sphere.materials = [material]
        let node = SCNNode(geometry: sphere)
        node.position = position
        node.name = name
        return node
    }

    private func label(_ text: String, at position: SCNVector3) -> SCNNode {
        let geometry = SCNText(string: text, extrusionDepth: 0.2)
        geometry.font = UIFont.systemFont(ofSize: 6, weight: .semibold)
        geometry.flatness = 0.2
        let material = SCNMaterial()
        material.diffuse.contents = UIColor.white
        material.emission.contents = UIColor.white
        geometry.materials = [material]
        let node = SCNNode(geometry: geometry)
        node.scale = SCNVector3(0.012, 0.012, 0.012)
        node.position = position
        let billboard = SCNBillboardConstraint()
        billboard.freeAxes = .all
        node.constraints = [billboard]
        return node
    }

    private func line(from start: SCNVector3, to end: SCNVector3, color: UIColor) -> SCNNode {
        let dx = end.x - start.x
        let dy = end.y - start.y
        let dz = end.z - start.z
        let length = CGFloat(sqrt(dx * dx + dy * dy + dz * dz))
        let cylinder = SCNCylinder(radius: 0.006, height: length)
        let material = SCNMaterial()
        material.diffuse.contents = color
        material.emission.contents = color
        cylinder.materials = [material]
        let node = SCNNode(geometry: cylinder)
        node.position = SCNVector3((start.x + end.x) / 2, (start.y + end.y) / 2, (start.z + end.z) / 2)
        node.look(at: end, up: SCNVector3(0, 1, 0), localFront: SCNVector3(0, 1, 0))
        return node
    }

    /// Cone of the chosen angle, opening straight up from this iPhone.
    private func cone(at latitude: Double, longitude: Double, limitDegrees: Int) -> SCNNode {
        let height: CGFloat = 0.48
        let radius = height * CGFloat(tan(Double(limitDegrees) * .pi / 180))
        let geometry = SCNCone(topRadius: radius, bottomRadius: 0.004, height: height)
        let material = SCNMaterial()
        material.diffuse.contents = UIColor(red: 0.95, green: 0.55, blue: 0.32, alpha: 0.28)
        material.emission.contents = UIColor(red: 0.7, green: 0.28, blue: 0.16, alpha: 0.18)
        material.transparency = 0.45
        material.isDoubleSided = true
        material.writesToDepthBuffer = false
        geometry.materials = [material]
        let node = SCNNode(geometry: geometry)
        let base = EarthMesh.point(latitude: latitude, longitude: longitude, radius: 1.01)
        let tip = EarthMesh.point(latitude: latitude, longitude: longitude, radius: 1.01 + Float(height))
        node.position = SCNVector3((base.x + tip.x) / 2, (base.y + tip.y) / 2, (base.z + tip.z) / 2)
        node.look(at: tip, up: SCNVector3(0, 1, 0), localFront: SCNVector3(0, 1, 0))
        return node
    }
}

private enum EarthMesh {
    static func point(latitude: Double, longitude: Double, radius: Float) -> SCNVector3 {
        let lat = Float(latitude * .pi / 180)
        let lon = Float(longitude * .pi / 180)
        return SCNVector3(
            radius * cos(lat) * sin(lon),
            radius * sin(lat),
            radius * cos(lat) * cos(lon)
        )
    }

    static func geometry() -> SCNGeometry {
        let slices = 64
        let stacks = 32
        var vertices: [SCNVector3] = []
        var normals: [SCNVector3] = []
        var uvs: [CGPoint] = []
        var indices: [Int32] = []

        for stack in 0...stacks {
            let v = Float(stack) / Float(stacks)
            let lat = 90 - Double(v) * 180
            for slice in 0...slices {
                let u = Float(slice) / Float(slices)
                let lon = Double(u) * 360 - 180
                let point = point(latitude: lat, longitude: lon, radius: 1)
                vertices.append(point)
                normals.append(point)
                uvs.append(CGPoint(x: CGFloat(u), y: CGFloat(v)))
            }
        }

        let stride = slices + 1
        for stack in 0..<stacks {
            for slice in 0..<slices {
                let a = Int32(stack * stride + slice)
                let b = Int32((stack + 1) * stride + slice)
                let c = Int32(stack * stride + slice + 1)
                let d = Int32((stack + 1) * stride + slice + 1)
                indices.append(contentsOf: [a, b, c, c, b, d])
            }
        }

        let vertexSource = SCNGeometrySource(vertices: vertices)
        let normalSource = SCNGeometrySource(normals: normals)
        let uvSource = SCNGeometrySource(textureCoordinates: uvs)
        let element = SCNGeometryElement(indices: indices, primitiveType: .triangles)
        let geometry = SCNGeometry(sources: [vertexSource, normalSource, uvSource], elements: [element])
        let material = SCNMaterial()
        material.diffuse.contents = EarthTexture.image()
        material.specular.contents = UIColor(white: 0.25, alpha: 1)
        material.shininess = 0.15
        material.locksAmbientWithDiffuse = true
        geometry.materials = [material]
        return geometry
    }
}

private enum EarthTexture {
    static func image() -> UIImage {
        let size = CGSize(width: 1024, height: 512)
        let renderer = UIGraphicsImageRenderer(size: size)
        return renderer.image { context in
            let cg = context.cgContext
            let ocean = CGGradient(
                colorsSpace: CGColorSpaceCreateDeviceRGB(),
                colors: [
                    UIColor(red: 0.07, green: 0.28, blue: 0.48, alpha: 1).cgColor,
                    UIColor(red: 0.05, green: 0.18, blue: 0.36, alpha: 1).cgColor
                ] as CFArray,
                locations: [0, 1]
            )
            if let ocean {
                cg.drawLinearGradient(ocean, start: .zero, end: CGPoint(x: 0, y: size.height), options: [])
            }

            UIColor(red: 0.33, green: 0.52, blue: 0.28, alpha: 1).setFill()
            for continent in continents {
                let path = UIBezierPath()
                for (index, point) in continent.enumerated() {
                    let pixel = CGPoint(
                        x: CGFloat((point.lon + 180) / 360) * size.width,
                        y: CGFloat((90 - point.lat) / 180) * size.height
                    )
                    if index == 0 {
                        path.move(to: pixel)
                    } else {
                        path.addLine(to: pixel)
                    }
                }
                path.close()
                path.fill()
            }

            UIColor(red: 0.86, green: 0.91, blue: 0.93, alpha: 0.95).setFill()
            UIBezierPath(rect: CGRect(x: 0, y: 0, width: size.width, height: 18)).fill()
            UIBezierPath(rect: CGRect(x: 0, y: size.height - 22, width: size.width, height: 22)).fill()
        }
    }

    private struct Place {
        var lat: Double
        var lon: Double
    }

    /// Coarse outlines, enough for the globe to read as Earth.
    private static let continents: [[Place]] = [
        // North America
        [Place(lat: 72, lon: -168), Place(lat: 70, lon: -140), Place(lat: 60, lon: -140), Place(lat: 55, lon: -130), Place(lat: 48, lon: -125), Place(lat: 32, lon: -117), Place(lat: 23, lon: -110), Place(lat: 16, lon: -95), Place(lat: 18, lon: -88), Place(lat: 25, lon: -80), Place(lat: 31, lon: -81), Place(lat: 45, lon: -67), Place(lat: 47, lon: -53), Place(lat: 60, lon: -64), Place(lat: 68, lon: -80), Place(lat: 74, lon: -95), Place(lat: 72, lon: -120)],
        // South America
        [Place(lat: 12, lon: -72), Place(lat: 8, lon: -60), Place(lat: -5, lon: -35), Place(lat: -23, lon: -42), Place(lat: -40, lon: -62), Place(lat: -55, lon: -68), Place(lat: -52, lon: -74), Place(lat: -18, lon: -70), Place(lat: -5, lon: -80), Place(lat: 8, lon: -77)],
        // Africa
        [Place(lat: 37, lon: -6), Place(lat: 32, lon: 10), Place(lat: 31, lon: 32), Place(lat: 12, lon: 43), Place(lat: -5, lon: 40), Place(lat: -26, lon: 33), Place(lat: -35, lon: 20), Place(lat: -18, lon: 12), Place(lat: 5, lon: 9), Place(lat: 5, lon: -8), Place(lat: 15, lon: -17), Place(lat: 28, lon: -13)],
        // Europe
        [Place(lat: 71, lon: 25), Place(lat: 60, lon: 30), Place(lat: 54, lon: 20), Place(lat: 45, lon: 14), Place(lat: 36, lon: -6), Place(lat: 43, lon: -9), Place(lat: 51, lon: -5), Place(lat: 58, lon: -6), Place(lat: 62, lon: 5), Place(lat: 70, lon: 20)],
        // Asia
        [Place(lat: 77, lon: 100), Place(lat: 70, lon: 180), Place(lat: 66, lon: 170), Place(lat: 60, lon: 163), Place(lat: 52, lon: 142), Place(lat: 35, lon: 140), Place(lat: 22, lon: 120), Place(lat: 8, lon: 105), Place(lat: 1, lon: 104), Place(lat: 8, lon: 77), Place(lat: 25, lon: 67), Place(lat: 25, lon: 57), Place(lat: 40, lon: 50), Place(lat: 45, lon: 40), Place(lat: 55, lon: 38), Place(lat: 70, lon: 60), Place(lat: 75, lon: 90)],
        // Australia
        [Place(lat: -11, lon: 132), Place(lat: -12, lon: 142), Place(lat: -25, lon: 153), Place(lat: -38, lon: 146), Place(lat: -35, lon: 117), Place(lat: -22, lon: 114), Place(lat: -14, lon: 126)],
        // Greenland
        [Place(lat: 83, lon: -30), Place(lat: 76, lon: -18), Place(lat: 70, lon: -22), Place(lat: 60, lon: -44), Place(lat: 68, lon: -54), Place(lat: 78, lon: -68), Place(lat: 83, lon: -40)]
    ]
}
