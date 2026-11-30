class_name MapPoolCard
extends Resource
## Une carte du réservoir : octets compressés Zstd (var_to_bytes d'un enregistrement, voir MapPool).
## Enveloppé dans une Resource pour que l'export (PC comme Web) l'embarque sans filtre particulier.
@export var data: PackedByteArray = PackedByteArray()
