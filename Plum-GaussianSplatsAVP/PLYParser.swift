/*
See the LICENSE.txt file for this sample’s licensing information.

Abstract:
Parses binary PLY files exported by 3D Gaussian Splatting tools and deinterleaves
  the splat data into per-field GPU buffers ready for the RealityKit splatting API.
*/

import Foundation
import RealityKit

// MARK: - PLY format overview
//
// A PLY file starts with a plain-text header that declares each `element`
// (such as `vertex`) and its typed `property` fields. The header also
// specifies the body format: ASCII or binary, little- or big-endian.
// After `end_header`, the body packs each element's records in declaration
// order, with no padding.
//
// Splat files store one splat per `vertex` record, using little-endian
// binary and these float properties:
//
//   x, y, z         position
//   f_dc_0..2       diffuse color (degree-0 spherical harmonics)
//   f_rest_0..N     higher-order SH coefficients, channel-major:
//                   all R, then all G, then all B
//   opacity         pre-sigmoid logit; apply sigmoid to get alpha
//   scale_0..2      per-axis log-space scale; apply exp to get scale
//   rot_0..3        orientation quaternion (w, x, y, z)
//
// To reach the vertex data, walk every preceding element and sum its
// per-record size times its count.

nonisolated struct PLYProperty {
    /// The float index within a vertex row.
    var index = 0
    /// The number of floats for this property.
    var stride = 0
}

nonisolated struct GaussianSplatData {
    let data: Data
    let splatCount: UInt64
    let degreeSH: UInt8
    /// The number of RGB spherical harmonics triplets, excluding the diffuse color.
    let tupleSH: UInt8
    /// The total float count per splat row.
    let lineStride: Int

    let position, scale, rotation, opacity: PLYProperty
    /// The `f_dc_0..2` properties.
    let diffuseColor: PLYProperty
    /// The `f_rest_0..N` properties; the stride includes the diffuse color in the output buffer.
    let sphericalHarmonics: PLYProperty
}

// MARK: - Header parsing

private nonisolated struct PLYHeader {
    var vertexCount: UInt64 = 0
    var binaryStart: Int = 0
    var propertyCount: Int = 0
    var numSHCoeffs: UInt8 = 0
    var position = PLYProperty()
    var scale = PLYProperty()
    var rotation = PLYProperty()
    var diffuseColor = PLYProperty()
    var sphericalHarmonics = PLYProperty()
    var opacity = PLYProperty()
    var inVertexElement = false

    struct ElementInfo {
        let name: String
        let count: UInt64
        var byteSize: Int = 0
    }
    var elements: [ElementInfo] = []
}

nonisolated extension PLYHeader {
    /// Processes one ASCII header line. Returns `true` when `end_header` is reached.
    mutating func processLine(_ line: String, endingAt idx: Int) throws -> Bool {
        if line.hasPrefix("element ") {
            let parts = line.components(separatedBy: .whitespaces)
            if parts.count >= 3, let count = UInt64(parts[2]) {
                let name = parts[1]
                elements.append(ElementInfo(name: name, count: count))
                inVertexElement = (name == "vertex")
                if inVertexElement { vertexCount = count }
            }
        } else if line == "end_header" {
            binaryStart = idx + 1
            return true
        } else if line.hasPrefix("property") {
            try processProperty(line)
        }
        return false
    }

    private mutating func processProperty(_ line: String) throws {
        let parts = line.components(separatedBy: .whitespaces)
        let typeName = parts[1]
        let typeSize = propertyTypeSize(typeName)
        guard typeSize > 0 else {
            throw GaussianSplatError.invalidData("Unsupported property type in PLY: \(typeName)")
        }

        // Track byte size for every element so we can compute the vertex data offset.
        if !elements.isEmpty {
            elements[elements.count - 1].byteSize += typeSize
        }

        guard inVertexElement, typeName == "float" else { return }

        let name = parts[2]
        assignVertexField(named: name)
        if name.hasPrefix("f_rest") { numSHCoeffs += 1 }
        propertyCount += 1
    }

    private mutating func assignVertexField(named name: String) {
        switch name {
        case "x":        position           = PLYProperty(index: propertyCount, stride: 3)
        case "f_dc_0":   diffuseColor       = PLYProperty(index: propertyCount, stride: 3)
        case "opacity":  opacity            = PLYProperty(index: propertyCount, stride: 1)
        case "rot_0":    rotation           = PLYProperty(index: propertyCount, stride: 4)
        case "scale_0":  scale              = PLYProperty(index: propertyCount, stride: 3)
        case "f_rest_0": sphericalHarmonics = PLYProperty(index: propertyCount, stride: 3)
        default: break // continuation of current property, like position .y or .z
        }
    }

    /// Returns the byte size of a PLY scalar property type, or `0` if the type is unsupported.
    private func propertyTypeSize(_ typeName: String) -> Int {
        switch typeName {
        case "float", "int",
              "uint":           return 4
        case "uchar":           return 1
        case "double", "int64": return 8
        case "short", "ushort": return 2
        default:                return 0
        }
    }
}

// MARK: - File loading

/// Reads the PLY file at `url`, parses its header, locates the binary `vertex`
/// section, and returns a `GaussianSplatData` that points into the loaded data
/// with the offsets needed to walk each splat field.
nonisolated func readGaussianSplatFile(_ url: URL) throws -> GaussianSplatData {
    let fileData = try Data(contentsOf: url)
    let header = try parseHeader(from: fileData)

    guard header.binaryStart > 0 else {
        throw GaussianSplatError.invalidData("Missing end_header in PLY file")
    }
    guard header.vertexCount > 0 else {
        throw GaussianSplatError.invalidData("No vertices found in PLY file")
    }
    guard let vertexElementIndex = header.elements.firstIndex(where: { $0.name == "vertex" }) else {
        throw GaussianSplatError.invalidData("No vertex element found in PLY file")
    }

    // Sum byte sizes of all elements that appear before vertex in the binary section.
    var vertexDataOffset = 0
    for index in 0..<vertexElementIndex {
        vertexDataOffset += header.elements[index].byteSize * Int(header.elements[index].count)
    }

    let vertexByteCount = 4 * header.propertyCount * Int(header.vertexCount)
    let vertexStart = header.binaryStart + vertexDataOffset
    let vertexEnd = vertexStart + vertexByteCount
    guard vertexEnd <= fileData.count else {
        throw GaussianSplatError.invalidData(
            "Expected at least \(vertexByteCount) bytes, got \(fileData.count - vertexStart)"
        )
    }
    let binary = fileData.subdata(in: vertexStart..<vertexEnd)

    let tupleSH = UInt8(Float(header.numSHCoeffs) / 3)
    let degreeSH = UInt8(sqrt(Float(tupleSH + 1)) - 1)
    var shProp = header.sphericalHarmonics
    shProp.stride *= Int(tupleSH + 1)

    return GaussianSplatData(
        data: binary,
        splatCount: header.vertexCount,
        degreeSH: degreeSH,
        tupleSH: tupleSH,
        lineStride: header.propertyCount,
        position: header.position,
        scale: header.scale,
        rotation: header.rotation,
        opacity: header.opacity,
        diffuseColor: header.diffuseColor,
        sphericalHarmonics: shProp
    )
}

/// Walks the file byte by byte until `end_header`, feeding each line to
/// `PLYHeader.processLine`. Stops at the first byte after `end_header`, which
/// is also the first byte of the binary body.
private nonisolated func parseHeader(from fileData: Data) throws -> PLYHeader {
    var header = PLYHeader()
    var line = ""
    for (idx, byte) in fileData.enumerated() {
        if byte == 0xA {
            if try header.processLine(line, endingAt: idx) { break }
            line = ""
        } else {
            line.append(Character(Unicode.Scalar(byte)))
        }
    }
    return header
}

// MARK: - Deinterleaving

/// Copies a single PLY field from interleaved float data into a destination buffer.
private nonisolated func copyPLYField(
    _ prop: PLYProperty,
    from floats: UnsafeBufferPointer<Float>,
    into buffer: LowLevelBuffer?,
    count: Int,
    lineStride: Int
) {
    buffer?.withUnsafeMutableBytes { dst in
        let out = dst.bindMemory(to: Float.self)
        var srcOff = prop.index
        var dstOff = 0
        for _ in 0..<count {
            for floatIdx in 0..<prop.stride {
                out[dstOff + floatIdx] = floats[srcOff + floatIdx]
            }
            srcOff += lineStride
            dstOff += prop.stride
        }
    }
}

/// Writes the combined SH+DC buffer: prepends DC (diffuse color), then transposes
/// higher-order coefficients from channel-major (PLY) to RGB-interleaved (GPU) order.
///
/// PLY layout:  [R0...RN, G0...GN, B0...BN] per splat
/// GPU layout:  [RGB_dc, RGB_0, RGB_1, ..., RGB_N] per splat
private nonisolated func fillSHBuffer(_ buffer: LowLevelBuffer?, from splatData: GaussianSplatData) {
    buffer?.withUnsafeMutableBytes { dst in
        splatData.data.withUnsafeBytes { src in
            let floats = src.bindMemory(to: Float.self)
            let out = dst.bindMemory(to: Float.self)
            let count = Int(splatData.splatCount)
            var dstOff = 0
            for splatIdx in 0..<count {
                let dcBase = splatData.diffuseColor.index + splatIdx * splatData.lineStride
                out[dstOff] = floats[dcBase]; out[dstOff + 1] = floats[dcBase + 1]; out[dstOff + 2] = floats[dcBase + 2]
                dstOff += 3
                guard splatData.tupleSH > 0 else { continue }
                let shBase = splatData.sphericalHarmonics.index + splatIdx * splatData.lineStride
                for tuple in 0..<Int(splatData.tupleSH) {
                    for channel in 0..<3 {
                        out[dstOff] = floats[shBase + channel * Int(splatData.tupleSH) + tuple]
                        dstOff += 1
                    }
                }
            }
        }
    }
}

/// Deinterleaves the packed PLY binary data into separate per-field GPU buffers.
///
/// The PLY binary section stores all properties for each splat consecutively
/// (AoS layout). This function extracts each field into its own `LowLevelBuffer`
/// (SoA layout) as required by the RealityKit splatting API.
nonisolated func deinterleaveGaussianSplatData(_ splatData: GaussianSplatData) throws -> GaussianSplatBuffers {
    let count = Int(splatData.splatCount)
    func aligned(_ prop: PLYProperty) -> Int { (count * prop.stride * 4 + 15) & ~0xF }

    let positionBuffer = try? LowLevelBuffer(descriptor: .init(capacity: aligned(splatData.position), sizeMultiple: 16))
    let scaleBuffer = try? LowLevelBuffer(descriptor: .init(capacity: aligned(splatData.scale), sizeMultiple: 16))
    let rotationBuffer = try? LowLevelBuffer(descriptor: .init(capacity: aligned(splatData.rotation), sizeMultiple: 16))
    let opacityBuffer = try? LowLevelBuffer(descriptor: .init(capacity: aligned(splatData.opacity), sizeMultiple: 16))
    let shBuffer = try? LowLevelBuffer(descriptor: .init(capacity: aligned(splatData.sphericalHarmonics), sizeMultiple: 16))

    splatData.data.withUnsafeBytes { (src: UnsafeRawBufferPointer) in
        let floats = src.bindMemory(to: Float.self)
        copyPLYField(splatData.position, from: floats, into: positionBuffer, count: count, lineStride: splatData.lineStride)
        copyPLYField(splatData.scale, from: floats, into: scaleBuffer, count: count, lineStride: splatData.lineStride)
        copyPLYField(splatData.rotation, from: floats, into: rotationBuffer, count: count, lineStride: splatData.lineStride)
        copyPLYField(splatData.opacity, from: floats, into: opacityBuffer, count: count, lineStride: splatData.lineStride)
    }

    fillSHBuffer(shBuffer, from: splatData)

    return GaussianSplatBuffers(
        splatCount: splatData.splatCount,
        degreeSH: splatData.degreeSH,
        tupleSH: splatData.tupleSH,
        positionBuffer: positionBuffer,
        scaleBuffer: scaleBuffer,
        rotationBuffer: rotationBuffer,
        opacityBuffer: opacityBuffer,
        shBuffer: shBuffer
    )
}
