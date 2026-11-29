// Generated from ThirdParty/Anime4K by Tools/convert-anime4k.py.
// Do not edit -- see Anime4KFilter.swift for the runtime that reads this.

import CoreGraphics

/// One pass of an Anime4K chain, as the shader's own directives describe it.
struct Anime4KPass: Sendable {
    /// The Metal function this pass compiled to.
    let function: String
    /// Which images it reads, by the names the shader uses. `MAIN` is the
    /// picture as it stands; the rest are earlier passes' output.
    let binds: [String]
    /// Where its output goes. `MAIN` replaces the picture.
    let save: String
    /// Whose size the output takes, and times what.
    let sizedLike: String
    let scale: CGFloat
}

enum Anime4KChain {
    static let restore: [Anime4KPass] = [
        Anime4KPass(
            function: "a4k_restore_0",
            binds: ["MAIN"],
            save: "conv2d_tf",
            sizedLike: "MAIN",
            scale: 1.0
        ),
        Anime4KPass(
            function: "a4k_restore_1",
            binds: ["conv2d_tf"],
            save: "conv2d_1_tf",
            sizedLike: "conv2d_tf",
            scale: 1.0
        ),
        Anime4KPass(
            function: "a4k_restore_2",
            binds: ["conv2d_1_tf"],
            save: "conv2d_2_tf",
            sizedLike: "conv2d_1_tf",
            scale: 1.0
        ),
        Anime4KPass(
            function: "a4k_restore_3",
            binds: ["MAIN", "conv2d_2_tf"],
            save: "MAIN",
            sizedLike: "conv2d_2_tf",
            scale: 1.0
        ),
    ]

    static let upscaleX2: [Anime4KPass] = [
        Anime4KPass(
            function: "a4k_upscaleX2_0",
            binds: ["MAIN"],
            save: "conv2d_tf",
            sizedLike: "MAIN",
            scale: 1.0
        ),
        Anime4KPass(
            function: "a4k_upscaleX2_1",
            binds: ["conv2d_tf"],
            save: "conv2d_1_tf",
            sizedLike: "conv2d_tf",
            scale: 1.0
        ),
        Anime4KPass(
            function: "a4k_upscaleX2_2",
            binds: ["conv2d_1_tf"],
            save: "conv2d_2_tf",
            sizedLike: "conv2d_1_tf",
            scale: 1.0
        ),
        Anime4KPass(
            function: "a4k_upscaleX2_3",
            binds: ["conv2d_2_tf"],
            save: "conv2d_last_tf",
            sizedLike: "conv2d_2_tf",
            scale: 1.0
        ),
        Anime4KPass(
            function: "a4k_upscaleX2_4",
            binds: ["MAIN", "conv2d_last_tf"],
            save: "MAIN",
            sizedLike: "conv2d_last_tf",
            scale: 2.0
        ),
    ]

    static let restoreM: [Anime4KPass] = [
        Anime4KPass(
            function: "a4k_restoreM_0",
            binds: ["MAIN"],
            save: "conv2d_tf",
            sizedLike: "MAIN",
            scale: 1.0
        ),
        Anime4KPass(
            function: "a4k_restoreM_1",
            binds: ["conv2d_tf"],
            save: "conv2d_1_tf",
            sizedLike: "conv2d_tf",
            scale: 1.0
        ),
        Anime4KPass(
            function: "a4k_restoreM_2",
            binds: ["conv2d_1_tf"],
            save: "conv2d_2_tf",
            sizedLike: "conv2d_1_tf",
            scale: 1.0
        ),
        Anime4KPass(
            function: "a4k_restoreM_3",
            binds: ["conv2d_2_tf"],
            save: "conv2d_3_tf",
            sizedLike: "conv2d_2_tf",
            scale: 1.0
        ),
        Anime4KPass(
            function: "a4k_restoreM_4",
            binds: ["conv2d_3_tf"],
            save: "conv2d_4_tf",
            sizedLike: "conv2d_3_tf",
            scale: 1.0
        ),
        Anime4KPass(
            function: "a4k_restoreM_5",
            binds: ["conv2d_4_tf"],
            save: "conv2d_5_tf",
            sizedLike: "conv2d_4_tf",
            scale: 1.0
        ),
        Anime4KPass(
            function: "a4k_restoreM_6",
            binds: ["conv2d_5_tf"],
            save: "conv2d_6_tf",
            sizedLike: "conv2d_5_tf",
            scale: 1.0
        ),
        Anime4KPass(
            function: "a4k_restoreM_7",
            binds: ["MAIN", "conv2d_tf", "conv2d_1_tf", "conv2d_2_tf", "conv2d_3_tf", "conv2d_4_tf", "conv2d_5_tf", "conv2d_6_tf"],
            save: "MAIN",
            sizedLike: "conv2d_tf",
            scale: 1.0
        ),
    ]

    static let upscaleX2M: [Anime4KPass] = [
        Anime4KPass(
            function: "a4k_upscaleX2M_0",
            binds: ["MAIN"],
            save: "conv2d_tf",
            sizedLike: "MAIN",
            scale: 1.0
        ),
        Anime4KPass(
            function: "a4k_upscaleX2M_1",
            binds: ["conv2d_tf"],
            save: "conv2d_1_tf",
            sizedLike: "conv2d_tf",
            scale: 1.0
        ),
        Anime4KPass(
            function: "a4k_upscaleX2M_2",
            binds: ["conv2d_1_tf"],
            save: "conv2d_2_tf",
            sizedLike: "conv2d_1_tf",
            scale: 1.0
        ),
        Anime4KPass(
            function: "a4k_upscaleX2M_3",
            binds: ["conv2d_2_tf"],
            save: "conv2d_3_tf",
            sizedLike: "conv2d_2_tf",
            scale: 1.0
        ),
        Anime4KPass(
            function: "a4k_upscaleX2M_4",
            binds: ["conv2d_3_tf"],
            save: "conv2d_4_tf",
            sizedLike: "conv2d_3_tf",
            scale: 1.0
        ),
        Anime4KPass(
            function: "a4k_upscaleX2M_5",
            binds: ["conv2d_4_tf"],
            save: "conv2d_5_tf",
            sizedLike: "conv2d_4_tf",
            scale: 1.0
        ),
        Anime4KPass(
            function: "a4k_upscaleX2M_6",
            binds: ["conv2d_5_tf"],
            save: "conv2d_6_tf",
            sizedLike: "conv2d_5_tf",
            scale: 1.0
        ),
        Anime4KPass(
            function: "a4k_upscaleX2M_7",
            binds: ["conv2d_tf", "conv2d_1_tf", "conv2d_2_tf", "conv2d_3_tf", "conv2d_4_tf", "conv2d_5_tf", "conv2d_6_tf"],
            save: "conv2d_last_tf",
            sizedLike: "conv2d_tf",
            scale: 1.0
        ),
        Anime4KPass(
            function: "a4k_upscaleX2M_8",
            binds: ["MAIN", "conv2d_last_tf"],
            save: "MAIN",
            sizedLike: "conv2d_last_tf",
            scale: 2.0
        ),
    ]

    static let restoreL: [Anime4KPass] = [
        Anime4KPass(
            function: "a4k_restoreL_0",
            binds: ["MAIN"],
            save: "conv2d_tf",
            sizedLike: "MAIN",
            scale: 1.0
        ),
        Anime4KPass(
            function: "a4k_restoreL_1",
            binds: ["MAIN"],
            save: "conv2d_tf1",
            sizedLike: "MAIN",
            scale: 1.0
        ),
        Anime4KPass(
            function: "a4k_restoreL_2",
            binds: ["conv2d_tf", "conv2d_tf1"],
            save: "conv2d_1_tf",
            sizedLike: "conv2d_tf",
            scale: 1.0
        ),
        Anime4KPass(
            function: "a4k_restoreL_3",
            binds: ["conv2d_tf", "conv2d_tf1"],
            save: "conv2d_1_tf1",
            sizedLike: "conv2d_tf",
            scale: 1.0
        ),
        Anime4KPass(
            function: "a4k_restoreL_4",
            binds: ["conv2d_1_tf", "conv2d_1_tf1"],
            save: "conv2d_2_tf",
            sizedLike: "conv2d_1_tf",
            scale: 1.0
        ),
        Anime4KPass(
            function: "a4k_restoreL_5",
            binds: ["conv2d_1_tf", "conv2d_1_tf1"],
            save: "conv2d_2_tf1",
            sizedLike: "conv2d_1_tf",
            scale: 1.0
        ),
        Anime4KPass(
            function: "a4k_restoreL_6",
            binds: ["conv2d_2_tf", "conv2d_2_tf1"],
            save: "conv2d_3_tf",
            sizedLike: "conv2d_2_tf",
            scale: 1.0
        ),
        Anime4KPass(
            function: "a4k_restoreL_7",
            binds: ["conv2d_2_tf", "conv2d_2_tf1"],
            save: "conv2d_3_tf1",
            sizedLike: "conv2d_2_tf",
            scale: 1.0
        ),
        Anime4KPass(
            function: "a4k_restoreL_8",
            binds: ["MAIN", "conv2d_3_tf", "conv2d_3_tf1"],
            save: "MAIN",
            sizedLike: "conv2d_3_tf",
            scale: 1.0
        ),
    ]

    static let upscaleX2L: [Anime4KPass] = [
        Anime4KPass(
            function: "a4k_upscaleX2L_0",
            binds: ["MAIN"],
            save: "conv2d_tf",
            sizedLike: "MAIN",
            scale: 1.0
        ),
        Anime4KPass(
            function: "a4k_upscaleX2L_1",
            binds: ["MAIN"],
            save: "conv2d_tf1",
            sizedLike: "MAIN",
            scale: 1.0
        ),
        Anime4KPass(
            function: "a4k_upscaleX2L_2",
            binds: ["conv2d_tf", "conv2d_tf1"],
            save: "conv2d_1_tf",
            sizedLike: "conv2d_tf",
            scale: 1.0
        ),
        Anime4KPass(
            function: "a4k_upscaleX2L_3",
            binds: ["conv2d_tf", "conv2d_tf1"],
            save: "conv2d_1_tf1",
            sizedLike: "conv2d_tf",
            scale: 1.0
        ),
        Anime4KPass(
            function: "a4k_upscaleX2L_4",
            binds: ["conv2d_1_tf", "conv2d_1_tf1"],
            save: "conv2d_2_tf",
            sizedLike: "conv2d_1_tf",
            scale: 1.0
        ),
        Anime4KPass(
            function: "a4k_upscaleX2L_5",
            binds: ["conv2d_1_tf", "conv2d_1_tf1"],
            save: "conv2d_2_tf1",
            sizedLike: "conv2d_1_tf",
            scale: 1.0
        ),
        Anime4KPass(
            function: "a4k_upscaleX2L_6",
            binds: ["conv2d_2_tf", "conv2d_2_tf1"],
            save: "conv2d_last_tf",
            sizedLike: "conv2d_2_tf",
            scale: 1.0
        ),
        Anime4KPass(
            function: "a4k_upscaleX2L_7",
            binds: ["conv2d_2_tf", "conv2d_2_tf1"],
            save: "conv2d_last_tf1",
            sizedLike: "conv2d_2_tf",
            scale: 1.0
        ),
        Anime4KPass(
            function: "a4k_upscaleX2L_8",
            binds: ["conv2d_2_tf", "conv2d_2_tf1"],
            save: "conv2d_last_tf2",
            sizedLike: "conv2d_2_tf",
            scale: 1.0
        ),
        Anime4KPass(
            function: "a4k_upscaleX2L_9",
            binds: ["MAIN", "conv2d_last_tf", "conv2d_last_tf1", "conv2d_last_tf2"],
            save: "MAIN",
            sizedLike: "conv2d_last_tf",
            scale: 2.0
        ),
    ]

}
