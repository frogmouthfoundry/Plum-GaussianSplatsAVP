/*
See the LICENSE.txt file for this sample’s licensing information.

Abstract:
Shared helpers that assemble a RealityKit Entity from a GaussianSplatBuffers
  struct. The PLY loader calls into here.
*/

import Foundation
import RealityKit

// MARK: - Shared types

/// GPU buffers for one splat asset. The PLY loader fills these in,
/// and the splat entity builder reads them out.
///
/// This type uses `@unchecked Sendable` because `LowLevelBuffer` does not
/// conform to `Sendable`. The loader writes to the buffers on a background
/// task and then passes them to the main actor. Nothing writes to them after
/// that, so passing the struct between tasks is safe.
struct GaussianSplatBuffers: @unchecked Sendable {
    let splatCount: UInt64
    let degreeSH: UInt8
    let tupleSH: UInt8

    let positionBuffer: LowLevelBuffer?
    let scaleBuffer: LowLevelBuffer?
    let rotationBuffer: LowLevelBuffer?
    let opacityBuffer: LowLevelBuffer?
    let shBuffer: LowLevelBuffer?
}

enum GaussianSplatError: Error {
    case invalidData(String)
}

// MARK: - Entity construction

// Gaussian Splats render only on device. The simulator build throws from
// `makeSplatEntity`, and only device builds compile the splat code below.
// Run this sample on an Apple Vision Pro to see the splats.
#if targetEnvironment(simulator)

@MainActor
func makeSplatEntity(from _: GaussianSplatBuffers, isLinear: Bool = false) throws -> Entity {
    throw GaussianSplatError.invalidData("Gaussian Splat rendering requires running on device")
}

#else

import Metal

// MARK: - Descriptor builders

/// Wraps a `LowLevelBuffer` in the descriptor the splat resource expects.
func makeDescriptor(
    buffer: LowLevelBuffer,
    format: MTLAttributeFormat,
    stride: Int
) -> GaussianSplatResource.BufferDescriptor {
    GaussianSplatResource.BufferDescriptor(buffer: buffer, format: format, stride: stride, offset: 0)
}

/// Builds the descriptor for the combined diffuse-plus-spherical-harmonics
/// buffer. The stride covers `tupleSH + 1` RGB triplets per splat (the +1 is
/// the diffuse color the buffer prepends).
func makeSHDescriptor(
    buffer: LowLevelBuffer,
    tupleSH: UInt8
) -> GaussianSplatResource.BufferDescriptor {
    makeDescriptor(buffer: buffer, format: .float3, stride: 3 * 4 * Int(tupleSH + 1))
}

/// Builds a `GaussianSplatComponent` from the loader's buffers. Pass
/// `isLinear: true` for assets whose scale and opacity values are
/// already in linear space and do not need the default exp/sigmoid activations.
@MainActor
func assembleSplatComponent(from buffers: GaussianSplatBuffers, isLinear: Bool = false) throws -> GaussianSplatComponent {
    guard let pos = buffers.positionBuffer,
          let scale = buffers.scaleBuffer,
          let rotation = buffers.rotationBuffer,
          let opacity = buffers.opacityBuffer,
          let shBuf = buffers.shBuffer else {
        throw GaussianSplatError.invalidData("One or more GPU buffers failed to allocate")
    }

    let degree = GaussianSplatResource.SphericalHarmonicDegree(rawValue: buffers.degreeSH) ?? .zero
    let bufferResource = try GaussianSplatResource.BufferResource(
        count: Int(buffers.splatCount),
        position: makeDescriptor(buffer: pos, format: .float3, stride: 3 * 4),
        scale: makeDescriptor(buffer: scale, format: .float3, stride: 3 * 4),
        rotation: makeDescriptor(buffer: rotation, format: .float4, stride: 4 * 4),
        opacity: makeDescriptor(buffer: opacity, format: .float, stride: 1 * 4),
        sphericalHarmonics: (makeSHDescriptor(buffer: shBuf, tupleSH: buffers.tupleSH), degree)
    )

    let splatResource = GaussianSplatResource(bufferResource)
    if isLinear {
        splatResource.scaleActivation   = .identity
        splatResource.opacityActivation = .identity
    } else {
        splatResource.scaleActivation   = .exponential
        splatResource.opacityActivation = .sigmoid
    }
    return GaussianSplatComponent(splatResource)
}

/// Builds a splat component from the loader's buffers and attaches it to a
/// fresh `Entity` ready to add to the scene.
@MainActor
func makeSplatEntity(from buffers: GaussianSplatBuffers, isLinear: Bool = false) throws -> Entity {
    let comp = try assembleSplatComponent(from: buffers, isLinear: isLinear)
    let entity = Entity()
    entity.components.set(comp)
    return entity
}

#endif
