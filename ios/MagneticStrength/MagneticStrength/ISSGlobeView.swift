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
    let trajectory: [ISSTrackPoint]
    @State private var flat = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Picker("Earth view", selection: $flat) {
                Text("3D").tag(false)
                Text("2D").tag(true)
            }
            .pickerStyle(.segmented)
            if flat {
                ISSFlatMap(
                    observerLatitude: observerLatitude,
                    observerLongitude: observerLongitude,
                    issLatitude: issLatitude,
                    issLongitude: issLongitude,
                    above: above
                )
                .aspectRatio(2, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                .accessibilityLabel(caption)
            } else {
                ISSGlobeRepresentable(
                    observerLatitude: observerLatitude,
                    observerLongitude: observerLongitude,
                    issLatitude: issLatitude,
                    issLongitude: issLongitude,
                    limitDegrees: limitDegrees,
                    above: above,
                    trajectory: trajectory
                )
                .frame(height: 320)
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                .accessibilityLabel(caption)
            }
            Text(caption)
                .font(.system(size: 13))
                .foregroundStyle(Color(red: 92 / 255, green: 86 / 255, blue: 76 / 255))
                .fixedSize(horizontal: false, vertical: true)
            Text(flat
                 ? "2D map of Earth. You and the ISS are marked on the surface."
                 : "Swipe to turn Earth. Pinch to move closer. The bright line is the coming orbit. The faint line is the path just flown. The ISS height is enlarged so the angle is easy to see.")
                .font(.system(size: 12))
                .foregroundStyle(Color(red: 92 / 255, green: 86 / 255, blue: 76 / 255))
                .fixedSize(horizontal: false, vertical: true)
            Text("Earth image: NASA Blue Marble.")
                .font(.system(size: 11))
                .foregroundStyle(Color(red: 92 / 255, green: 86 / 255, blue: 76 / 255))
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

/// Flat map of the same Earth image, with this iPhone and the ISS marked.
private struct ISSFlatMap: View {
    let observerLatitude: Double?
    let observerLongitude: Double?
    let issLatitude: Double?
    let issLongitude: Double?
    let above: Bool

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .topLeading) {
                Image("EarthTexture")
                    .resizable()
                    .scaledToFill()
                    .frame(width: geo.size.width, height: geo.size.height)
                    .clipped()
                if let observerLatitude, let observerLongitude, let issLatitude, let issLongitude {
                    Path { path in
                        path.move(to: point(latitude: observerLatitude, longitude: observerLongitude, size: geo.size))
                        path.addLine(to: point(latitude: issLatitude, longitude: issLongitude, size: geo.size))
                    }
                    .stroke(above ? Color(red: 141 / 255, green: 52 / 255, blue: 36 / 255) : Color.white.opacity(0.85), lineWidth: 1.5)
                }
                if let observerLatitude, let observerLongitude {
                    marker("You", color: Color(red: 0.95, green: 0.78, blue: 0.32), at: point(latitude: observerLatitude, longitude: observerLongitude, size: geo.size))
                }
                if let issLatitude, let issLongitude {
                    marker("ISS", color: above ? Color(red: 141 / 255, green: 52 / 255, blue: 36 / 255) : Color.white, at: point(latitude: issLatitude, longitude: issLongitude, size: geo.size))
                }
            }
        }
        .background(Color(red: 18 / 255, green: 28 / 255, blue: 42 / 255))
    }

    private func point(latitude: Double, longitude: Double, size: CGSize) -> CGPoint {
        CGPoint(
            x: CGFloat((longitude + 180) / 360) * size.width,
            y: CGFloat((90 - latitude) / 180) * size.height
        )
    }

    private func marker(_ title: String, color: Color, at point: CGPoint) -> some View {
        VStack(spacing: 2) {
            Circle()
                .fill(color)
                .frame(width: 10, height: 10)
            Text(title)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(.white)
                .shadow(radius: 1)
        }
        .position(point)
    }
}

private struct ISSGlobeRepresentable: UIViewRepresentable {
    var observerLatitude: Double?
    var observerLongitude: Double?
    var issLatitude: Double?
    var issLongitude: Double?
    var limitDegrees: Int
    var above: Bool
    var trajectory: [ISSTrackPoint]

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
            above: above,
            trajectory: trajectory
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
        above: Bool,
        trajectory: [ISSTrackPoint]
    ) {
        globe.childNode(withName: "markers", recursively: false)?.removeFromParentNode()
        globe.childNode(withName: "trajectory", recursively: false)?.removeFromParentNode()
        if trajectory.count >= 2 {
            globe.addChildNode(path(trajectory))
        }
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

    /// Orbit above Earth, plus the ground track on the surface.
    private func path(_ trajectory: [ISSTrackPoint]) -> SCNNode {
        let node = SCNNode()
        node.name = "trajectory"
        let now = Date().timeIntervalSince1970
        for index in 1..<trajectory.count {
            let previous = trajectory[index - 1]
            let current = trajectory[index]
            let future = current.timestamp >= now
            let orbitColor = future
                ? UIColor(red: 0.98, green: 0.72, blue: 0.28, alpha: 1)
                : UIColor(white: 0.75, alpha: 0.55)
            let groundColor = future
                ? UIColor(red: 0.98, green: 0.72, blue: 0.28, alpha: 0.7)
                : UIColor(white: 0.8, alpha: 0.35)
            let orbitStart = EarthMesh.point(latitude: previous.latitude, longitude: previous.longitude, radius: 1.34)
            let orbitEnd = EarthMesh.point(latitude: current.latitude, longitude: current.longitude, radius: 1.34)
            let groundStart = EarthMesh.point(latitude: previous.latitude, longitude: previous.longitude, radius: 1.014)
            let groundEnd = EarthMesh.point(latitude: current.latitude, longitude: current.longitude, radius: 1.014)
            node.addChildNode(line(from: orbitStart, to: orbitEnd, color: orbitColor))
            node.addChildNode(line(from: groundStart, to: groundEnd, color: groundColor))
        }
        return node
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
        let slices = 96
        let stacks = 48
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
                // SceneKit’s texture origin is the bottom of the image. The map’s north is at the top.
                uvs.append(CGPoint(x: CGFloat(u), y: CGFloat(1 - v)))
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
        material.diffuse.contents = UIImage(named: "EarthTexture") ?? UIColor(red: 0.07, green: 0.28, blue: 0.48, alpha: 1)
        material.specular.contents = UIColor(white: 0.25, alpha: 1)
        material.shininess = 0.15
        material.locksAmbientWithDiffuse = true
        geometry.materials = [material]
        return geometry
    }
}
