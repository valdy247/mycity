// Isolated MyCity VAT laboratory. Adapted from Antz VAT shader, MIT:
// antzGames/Godot_Vertex_Animation_Textures_Plugin @ 99ca132d77b98b6d1451ac24aa974d71ff21aba7.
// Original source + copyright/license: third_party/antz/.
// Adaptations: explicit lab clock, direct Godot-local positions/normals,
// preserved baked tangent frame, and opaque PBR shared by the rig control.
shader_type spatial;
render_mode cull_disabled;

uniform bool vat_enabled = true;
uniform float lab_time = 0.0;
uniform float vat_fps = 30.0;
uniform float vat_total_frames = 120.0;
// Diagnostic only: 1 albedo, 2 normal, 3 tangent, 4 original UV1.
uniform int vat_debug_mode = 0;
uniform sampler2D vat_positions : filter_nearest, repeat_disable;
uniform sampler2D vat_normals : filter_nearest, repeat_disable;
uniform sampler2D vat_tangents : filter_nearest, repeat_disable;

uniform vec4 surface_albedo : source_color = vec4(1.0);
uniform bool has_albedo_texture = false;
uniform sampler2D surface_albedo_texture : source_color, hint_default_white, filter_linear_mipmap, repeat_enable;
uniform bool has_normal_texture = false;
uniform sampler2D surface_normal_texture : hint_normal, filter_linear_mipmap, repeat_enable;
uniform float surface_normal_scale = 1.0;
uniform float surface_roughness = 1.0;
uniform bool has_roughness_texture = false;
uniform sampler2D surface_roughness_texture : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform vec4 roughness_channel = vec4(1.0, 0.0, 0.0, 0.0);
uniform float surface_metallic = 0.0;
uniform bool has_metallic_texture = false;
uniform sampler2D surface_metallic_texture : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform vec4 metallic_channel = vec4(1.0, 0.0, 0.0, 0.0);
uniform float surface_specular = 0.5;
uniform bool surface_vertex_color = false;
uniform vec3 surface_uv_scale = vec3(1.0);
uniform vec3 surface_uv_offset = vec3(0.0);
varying vec3 diagnostic_normal;
varying vec3 diagnostic_tangent;

void vertex() {
	if (vat_enabled) {
		// INSTANCE_CUSTOM: seconds offset, first frame, frame count, unused.
		float count = max(1.0, INSTANCE_CUSTOM.b);
		float progress = mod((lab_time + INSTANCE_CUSTOM.r) * vat_fps, count);
		float frame_a = INSTANCE_CUSTOM.g + floor(progress);
		float frame_b = INSTANCE_CUSTOM.g + mod(floor(progress) + 1.0, count);
		float weight = fract(progress);
		vec2 uv_a = vec2(UV2.x, (frame_a + 0.5) / vat_total_frames);
		vec2 uv_b = vec2(UV2.x, (frame_b + 0.5) / vat_total_frames);
		VERTEX = mix(texture(vat_positions, uv_a).xyz, texture(vat_positions, uv_b).xyz, weight);
		NORMAL = normalize(mix(texture(vat_normals, uv_a).xyz, texture(vat_normals, uv_b).xyz, weight));
		vec4 tangent = mix(texture(vat_tangents, uv_a), texture(vat_tangents, uv_b), weight);
		TANGENT = normalize(tangent.xyz);
		BINORMAL = normalize(cross(NORMAL, TANGENT)) * tangent.w;
	}
	diagnostic_normal = NORMAL;
	diagnostic_tangent = TANGENT;
	if (vat_debug_mode > 0) {
		NORMAL = vec3(0.0, 1.0, 0.0);
		TANGENT = vec3(1.0, 0.0, 0.0);
		BINORMAL = vec3(0.0, 0.0, 1.0);
	}
}

void fragment() {
	vec2 material_uv = UV * surface_uv_scale.xy + surface_uv_offset.xy;
	vec3 base = surface_albedo.rgb;
	if (has_albedo_texture) base *= texture(surface_albedo_texture, material_uv).rgb;
	if (surface_vertex_color) base *= COLOR.rgb;
	ALBEDO = base;
	ROUGHNESS = surface_roughness;
	if (has_roughness_texture) ROUGHNESS *= dot(texture(surface_roughness_texture, material_uv), roughness_channel);
	METALLIC = surface_metallic;
	if (has_metallic_texture) METALLIC *= dot(texture(surface_metallic_texture, material_uv), metallic_channel);
	SPECULAR = surface_specular;
	if (has_normal_texture && vat_debug_mode == 0) {
		NORMAL_MAP = texture(surface_normal_texture, material_uv).rgb;
		NORMAL_MAP_DEPTH = surface_normal_scale;
	}
	if (vat_debug_mode > 0) {
		ALBEDO = vec3(0.0);
		METALLIC = 0.0;
		SPECULAR = 0.0;
		if (vat_debug_mode == 1) EMISSION = base;
		if (vat_debug_mode == 2) EMISSION = diagnostic_normal * 0.5 + vec3(0.5);
		if (vat_debug_mode == 3) EMISSION = diagnostic_tangent * 0.5 + vec3(0.5);
		if (vat_debug_mode == 4) EMISSION = vec3(fract(material_uv), 0.0);
	}
}
