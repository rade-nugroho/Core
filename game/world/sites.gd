extends RefCounted

# Where each story situation happens, and how its three choices are carried out.
# "shoot": the choice is made by shooting that person. "hold": by holding E on the object.
# Choices are in the same order as the actions in story/data.gd.
const PLACES := {
	"medicine": {"name": "KLINIK MERIDIAN", "hook": "Seorang ibu menyiarkan permintaan tolong di kanal darurat. Suaranya dari klinik.", "where": "barat laut", "cell": Vector2i(0, 0), "color": Color("4fd6c2"),
		"people": [{"id": "guard", "name": "Penjaga Meridian", "at": Vector3(-1.5, 0, -5.5), "color": Color("3f5f66"), "armed": true}, {"id": "mother", "name": "Ibu", "at": Vector3(3.5, 0, -2), "color": Color("7a4b45"), "look": "long"}],
		"choices": [{"how": "shoot", "target": "guard"}, {"how": "hold", "label": "Lemari obat", "at": Vector3(-4, 0, -6.5), "time": 3.0}, {"how": "hold", "label": "Ibu", "at": Vector3(3.5, 0, -2), "time": 1.5, "person": true}]},
	"broadcast": {"name": "MENARA SIAR", "hook": "Staf wali kota memanggilku ke menara. Katanya ada yang harus didengar seluruh kota.", "where": "utara", "cell": Vector2i(2, 0), "color": Color("f2c14e"),
		"people": [{"id": "aide", "name": "Staf wali kota", "at": Vector3(1.5, 0, -4), "color": Color("50586e"), "look": "jacket"}],
		"choices": [{"how": "hold", "label": "Pemancar", "at": Vector3(-4.5, 0, -6), "time": 3.0}, {"how": "hold", "label": "Telepon keamanan", "at": Vector3(5.5, 0, -6), "time": 1.5}, {"how": "hold", "label": "Perekam siaran", "at": Vector3(5.5, 0, 0), "time": 2.0}]},
	"corvane": {"name": "CORVANE BIOTICS", "hook": "Ada pesan yang berulang dari gedung Corvane. Isinya cuma ketukan.", "where": "timur laut", "cell": Vector2i(4, 0), "color": Color("9be564"), "hollowed": 4,
		"people": [{"id": "researcher", "name": "Peneliti", "at": Vector3(0, 0, -5.5), "color": Color("b8bdc4"), "look": "coat"}],
		"choices": [{"how": "hold", "label": "Katup gas", "at": Vector3(-6, 0, -6), "time": 3.0}, {"how": "hold", "label": "Peneliti", "at": Vector3(0, 0, -5.5), "time": 1.5, "person": true}, {"how": "hold", "label": "Server riset", "at": Vector3(6, 0, -6), "time": 3.0}]},
	"warden": {"name": "STASIUN BAWAH", "hook": "Warden menyebut stasiun bawah tiga kali. Dia tidak pernah mengulang sesuatu tanpa alasan.", "where": "barat", "cell": Vector2i(0, 2), "color": Color("e9ecf2"),
		"people": [{"id": "warden", "name": "Warden", "at": Vector3(0, 0, -4.5), "color": Color("aeb6c4"), "ghost": true}],
		"choices": [{"how": "hold", "label": "Warden", "at": Vector3(0, 0, -4.5), "time": 1.5, "person": true}, {"how": "hold", "label": "Pintu keluar stasiun", "at": Vector3(-6, 0, 0), "time": 1.5}, {"how": "hold", "label": "Alat perekam", "at": Vector3(5.5, 0, -5), "time": 2.5}]},
	"convoy": {"name": "JALUR KONVOI", "hook": "Konvoi obat berhenti di jalur timur. Tidak akan lama.", "where": "timur", "cell": Vector2i(4, 2), "color": Color("ff8a4c"), "truck": true,
		"people": [{"id": "escort", "name": "Pengawal konvoi", "at": Vector3(-2.5, 0, -2.5), "color": Color("59513f"), "armed": true}],
		"choices": [{"how": "shoot", "target": "escort"}, {"how": "hold", "label": "Kabin truk", "at": Vector3(3.2, 0, -2.6), "time": 1.5}, {"how": "hold", "label": "Radio warga", "at": Vector3(-6, 0, -6), "time": 2.5}]},
	"witness": {"name": "PASAR MALAM", "hook": "Seseorang di pasar malam bilang dia pernah melihat wajah Mercy.", "where": "barat daya", "cell": Vector2i(0, 4), "color": Color("ff5d8f"),
		"people": [{"id": "witness", "name": "Saksi", "at": Vector3(0, 0, -5), "color": Color("6a5c7a"), "look": "hood"}],
		"choices": [{"how": "hold", "label": "Saksi", "at": Vector3(0, 0, -5), "time": 1.5, "person": true}, {"how": "shoot", "target": "witness"}, {"how": "hold", "label": "Jalan pulang", "at": Vector3(6, 0, 2), "time": 1.5}]},
	"kessin": {"name": "HOTEL VEYRA", "hook": "Aurel Kessin mau bertemu. Sendirian. Di hotel tempat kami dulu saling mengancam.", "where": "selatan", "cell": Vector2i(2, 4), "color": Color("b98cff"),
		"people": [{"id": "kessin", "name": "Aurel Kessin", "at": Vector3(0, 0, -5), "color": Color("2c2f3a"), "look": "coat"}],
		"choices": [{"how": "hold", "label": "Aurel Kessin", "at": Vector3(0, 0, -5), "time": 1.5, "person": true}, {"how": "hold", "label": "Pengeras suara", "at": Vector3(-6, 0, -3), "time": 2.0}, {"how": "hold", "label": "Koper Kessin", "at": Vector3(4, 0, -5.5), "time": 2.0}]},
	"debt": {"name": "BANK HALVEX", "hook": "Layar utang di bank Halvex berhenti berputar. Orang-orang mulai berkumpul.", "where": "tenggara", "cell": Vector2i(4, 4), "color": Color("58a6ff"),
		"people": [{"id": "worker", "name": "Buruh", "at": Vector3(2, 0, -1), "color": Color("6b5b43"), "look": "jacket"}],
		"choices": [{"how": "hold", "label": "Arsip utang", "at": Vector3(-5.5, 0, -6), "time": 3.0}, {"how": "hold", "label": "Pintu bank", "at": Vector3(0, 0, -6.5), "time": 1.5}, {"how": "hold", "label": "Mesin upah", "at": Vector3(5.5, 0, -6), "time": 3.0}]},
}

const CORE := {"name": "CORE", "where": "pusat", "cell": Vector2i(2, 2), "color": Color("ff4d4d")}
