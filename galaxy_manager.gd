extends Node3D

@export var multimesh_instance: MultiMeshInstance3D
@export var black_hole: Marker3D

var rd: RenderingDevice
var shader_rid: RID
var pos_texture_rid: RID
var vel_texture_rid: RID
var pipeline_rid: RID
var uniform_set_rid: RID

var TEX_SIZE: int = 128
var PARTICLE_COUNT: int = TEX_SIZE * TEX_SIZE # ile gwiazd
var gravity_strength: float = 50000.0

func _ready() -> void:
	if !multimesh_instance or !black_hole:
		print("Błąd: Podepnij MultiMeshInstance3D oraz Marker3D w Inspektorze!")
		return
		
	# Ustalamy ilość instancji w kodzie, żeby plik .tscn nie ważył 2MB
	multimesh_instance.multimesh.instance_count = PARTICLE_COUNT
	
	# 1. Inicjalizacja Rendering Device (UŻYWAMY GŁÓWNEGO URZĄDZENIA)
	rd = RenderingServer.get_rendering_device() # <- ZMIANA Z create_local_rendering_device()

	
	# 2. Ładowanie Compute Shadera
	var shader_file = load("res://Shaders/cosmic_physics.glsl")
	var shader_spirv = shader_file.get_spirv()
	shader_rid = rd.shader_create_from_spirv(shader_spirv)
	
	# 3. Przygotowanie danych dla DWÓCH tekstur
	var pos_data := PackedFloat32Array()
	var vel_data := PackedFloat32Array()
	
	for i in range(PARTICLE_COUNT):
		# Losowa pozycja w kształcie dysku z lekką grubością (oś Y)
		var angle = randf() * PI * 2.0
		var radius = randf_range(100.0, 1500.0)
		var height = randf_range(-3.0, 3.0) 
		
		var px = cos(angle) * radius
		var py = height
		var pz = sin(angle) * radius
		
		# Obliczanie wektora orbitalnego w 3D (Iloczyn wektorowy)
		# Chcemy, żeby gwiazdy krążyły prostopadle do wektora wskazującego środek
		var dir_to_center = Vector3(-px, -py, -pz).normalized()
		var up_vector = Vector3.UP
		var vel_dir = dir_to_center.cross(up_vector).normalized()
		
		# Prędkość w zależności od dystansu: v = sqrt(G*M / r)
		var speed = sqrt(gravity_strength / radius)
		
		# Zapis pozycji (X, Y, Z, W jako np. masa/wielkość)
		# Zamiast sztywnego 1.0, losujemy wielkość gwiazdy (np. od 0.3 do 2.5)
		var star_size = randf_range(0.6, 5.0)
		pos_data.append_array([px, py, pz, star_size])
		# Zapis prędkości (Vx, Vy, Vz, W jako np. temperatura)
		vel_data.append_array([vel_dir.x * speed, vel_dir.y * speed, vel_dir.z * speed, 1.0])

	# 4. Tworzenie tekstur na GPU
	var fmt = RDTextureFormat.new()
	fmt.width = TEX_SIZE
	fmt.height = TEX_SIZE    # <- TUTAJ ZMIANA z 1 na TEX_SIZE
	fmt.format = RenderingDevice.DATA_FORMAT_R32G32B32A32_SFLOAT
	fmt.usage_bits = RenderingDevice.TEXTURE_USAGE_STORAGE_BIT | RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT | RenderingDevice.TEXTURE_USAGE_CAN_UPDATE_BIT
	
	pos_texture_rid = rd.texture_create(fmt, RDTextureView.new(), [pos_data.to_byte_array()])
	vel_texture_rid = rd.texture_create(fmt, RDTextureView.new(), [vel_data.to_byte_array()])
	
	# 5. Spięcie z systemem renderowania Godota
	var pos_rd := Texture2DRD.new()
	pos_rd.texture_rd_rid = pos_texture_rid
	var vel_rd := Texture2DRD.new()
	vel_rd.texture_rd_rid = vel_texture_rid
	
	# Zakładamy, że ustawiłeś ShaderMaterial w 'Material Override' na MultiMeshInstance3D
	var mat = multimesh_instance.material_override as ShaderMaterial
	if mat:
		mat.set_shader_parameter("pos_tex", pos_rd)
		mat.set_shader_parameter("vel_tex", vel_rd)
	else:
		print("Ostrzeżenie: Brak ShaderMaterial w Material Override!")

	# 6. Przygotowanie potoku (Pipeline) i przypisanie obu tekstur do Compute Shadera
	var pos_uniform := RDUniform.new()
	pos_uniform.uniform_type = RenderingDevice.UNIFORM_TYPE_IMAGE
	pos_uniform.binding = 0
	pos_uniform.add_id(pos_texture_rid)
	
	var vel_uniform := RDUniform.new()
	vel_uniform.uniform_type = RenderingDevice.UNIFORM_TYPE_IMAGE
	vel_uniform.binding = 1
	vel_uniform.add_id(vel_texture_rid)
	
	pipeline_rid = rd.compute_pipeline_create(shader_rid)
	# Ważne: Przekazujemy tablicę z OBU uniformami na raz
	uniform_set_rid = rd.uniform_set_create([pos_uniform, vel_uniform], shader_rid, 0)

func _process(delta: float) -> void:
	if !rd: return
	
	var bh_pos = black_hole.global_position
	
	# Przygotowanie danych Push Constants
	# GLSL bardzo rygorystycznie podchodzi do pamięci. Przesyłamy:
	# vec4 (X, Y, Z, padding) - 16 bajtów
	# vec4 (gravity, delta, count, padding) - 16 bajtów
	# Łącznie 32 bajty
	var push_data := PackedFloat32Array([
		bh_pos.x, bh_pos.y, bh_pos.z, 0.0,
		gravity_strength, delta, float(PARTICLE_COUNT), 0.0
	])
	
	var compute_list = rd.compute_list_begin()
	rd.compute_list_bind_compute_pipeline(compute_list, pipeline_rid)
	rd.compute_list_bind_uniform_set(compute_list, uniform_set_rid, 0)
	rd.compute_list_set_push_constant(compute_list, push_data.to_byte_array(), push_data.size() * 4)
	
	var x_groups = ceil(float(PARTICLE_COUNT) / 256.0)
	rd.compute_list_dispatch(compute_list, x_groups, 1, 1)
	rd.compute_list_end()
	
	#rd.submit()
	#rd.sync() # Synchronizacja, by mieć pewność, że dane są gotowe przed rysowaniem klatki
