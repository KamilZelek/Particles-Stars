#[compute]
#version 450

layout(local_size_x = 256, local_size_y = 1, local_size_z = 1) in;

// Dwie tekstury jako nasze bazy danych
layout(rgba32f, binding = 0) uniform restrict image2D pos_tex;
layout(rgba32f, binding = 1) uniform restrict image2D vel_tex;

layout(push_constant, std430) uniform Params {
    vec4 black_hole_pos; // XYZ to pozycja, W to padding (GLSL wymaga wyrównania)
    float gravity_strength;
    float delta_time;
    float particle_count;
    float padding; // Wyrównanie do struktury vec4
} params;

void main() {
    int id = int(gl_GlobalInvocationID.x);
    if (id >= int(params.particle_count)) return;

    // Pobieramy rozmiar tekstury i liczymy koordynaty X, Y
    ivec2 tex_size = imageSize(pos_tex);
    ivec2 coords = ivec2(id % tex_size.x, id / tex_size.x);

    // Zamiast ivec2(id, 0), używamy obliczonych 'coords'
    vec4 p_data = imageLoad(pos_tex, coords);
    vec4 v_data = imageLoad(vel_tex, coords);
        
    vec3 pos = p_data.xyz;
    vec3 vel = v_data.xyz;

    // Matematyka 3D dla czarnej dziury
    vec3 dir = params.black_hole_pos.xyz - pos;
    float dist_sq = dot(dir, dir);
    float epsilon = 50.0; 
    float dist = sqrt(dist_sq + epsilon);

    vec3 gravity_force = (dir / dist) * (params.gravity_strength / (dist_sq + epsilon));

    vel += gravity_force * params.delta_time;
    vel *= 0.9999; // Tarcie - w 3D dysk akrecyjny formuje się wolniej!
    pos += vel * params.delta_time;

    // Zapis z powrotem używając coords
    imageStore(pos_tex, coords, vec4(pos, p_data.w));
    imageStore(vel_tex, coords, vec4(vel, v_data.w));
}