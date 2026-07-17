shader_type spatial;
// Ustawiamy tryb rysowania: brak cieni, ignorowanie światła, dodawanie kolorów (efekt glow)
render_mode unshaded, blend_add, cull_disabled;

uniform sampler2D pos_tex;
uniform sampler2D vel_tex;

void vertex() {
    // Odczyt z tekstury 2D
    ivec2 tex_size = textureSize(pos_tex, 0);
    ivec2 coords = ivec2(INSTANCE_ID % tex_size.x, INSTANCE_ID / tex_size.x);
    
    vec4 p_data = texelFetch(pos_tex, coords, 0);
    vec4 v_data = texelFetch(vel_tex, coords, 0);
	
    VERTEX.xy *= p_data.w;
    
    // BILLBOARD - to naprawi Twój problem "wydłużonych quadów"!
    // Sprawia, że kwadrat zawsze obraca się przodem do kamery
    MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
    MODELVIEW_MATRIX[3].xyz += (VIEW_MATRIX * vec4(p_data.xyz, 0.0)).xyz;
    
    float speed = length(v_data.xyz);
    COLOR = vec4(clamp(speed * 0.1, 0.2, 1.0), 0.5, 1.0 - clamp(speed*0.05, 0.0, 0.8), 1.0);
}

void fragment() {
    ALBEDO = COLOR.rgb;
}