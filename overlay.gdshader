shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_opaque;

uniform vec4 grid_color : source_color = vec4(1.0, 1.0, 1.0, 0.5);
uniform float grid_size = 1.0; 
uniform float line_thickness = 0.05; 
uniform vec2 offset = vec2(0.0, 0.0); 

void fragment() {
    vec2 world_pos = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xz;
    vec2 adjusted_pos = world_pos - offset;
    
    // Основная сетка
    vec2 grid_uv = mod(adjusted_pos, grid_size);
    bool on_line_x = grid_uv.x < line_thickness || grid_uv.x > (grid_size - line_thickness);
    bool on_line_y = grid_uv.y < line_thickness || grid_uv.y > (grid_size - line_thickness);
    bool is_main = on_line_x || on_line_y;
    
    // Вспомогательная сетка (линии в 2 раза тоньше)
    vec2 sub_uv = mod(adjusted_pos, grid_size / 2.0);
    float sub_thick = line_thickness * 0.5; 
    bool on_sub_x = sub_uv.x < sub_thick || sub_uv.x > ((grid_size / 2.0) - sub_thick);
    bool on_sub_y = sub_uv.y < sub_thick || sub_uv.y > ((grid_size / 2.0) - sub_thick);
    bool is_sub = on_sub_x || on_sub_y;

    if (is_main) {
        ALBEDO = grid_color.rgb;
        ALPHA = grid_color.a;
    } else if (is_sub) {
        ALBEDO = grid_color.rgb;
        ALPHA = grid_color.a * 0.5; // В два раза прозрачнее
    } else {
        ALPHA = 0.0; 
    }
}