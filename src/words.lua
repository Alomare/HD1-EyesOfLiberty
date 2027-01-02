-- Written by tools/build_words.py: the words of the pause menu's rows, by language. Labels, groups and
-- choices come from obsidian.json, the infos from the tool.
local function w(en, pt, zh, fr, es, ru)
	-- The game calls Simplified Chinese "chs", and Obsidian API looks words up by that name.
	return { en = en, ["pt-BR"] = pt, ["zh-CN"] = zh, chs = zh, fr = fr, es = es, ru = ru }
end
return {
	groups = {
		camera = w("Camera", "Câmera", "镜头", "Caméra", "Cámara", "Камера"),
		first = w("First person", "Primeira pessoa", "第一人称", "Première personne", "Primera persona", "От первого лица"),
		events = w("Camera events", "Eventos de câmera", "镜头事件", "Événements de caméra", "Eventos de cámara", "События камеры"),
		shake = w("Camera shake", "Tremor de câmera", "镜头震动", "Tremblement de caméra", "Temblor de cámara", "Тряска камеры"),
		vehicles = w("Vehicles", "Veículos", "载具", "Véhicules", "Vehículos", "Техника"),
		aim = w("Aiming", "Mira", "瞄准", "Visée", "Puntería", "Прицеливание"),
		ammo = w("Ammo bar", "Barra de munição", "弹药条", "Barre de munitions", "Barra de munición", "Полоса боеприпасов"),
		navigation = w("Compass and pings", "Bússola e marcações", "指南针与标记", "Boussole et marquages", "Brújula y marcas", "Компас и метки"),
		indicators = w("Indicators", "Indicadores", "指示器", "Indicateurs", "Indicadores", "Индикаторы"),
		damage = w("Damage and alarms", "Dano e alarmes", "伤害与警报", "Dégâts et alarmes", "Daño y alarmas", "Урон и тревоги"),
		picture = w("Picture", "Imagem", "画面", "Image", "Imagen", "Изображение"),
		split = w("Split screen", "Tela dividida", "分屏", "Écran partagé", "Pantalla dividida", "Разделённый экран"),
		lobby = w("Session features", "Recursos da partida", "联机功能", "Fonctions de la partie", "Funciones de la partida", "Функции лобби"),
	},
	rows = {
		camera_mode = {
			label = w("Camera mode", "Modo de câmera", "镜头模式", "Mode de caméra", "Modo de cámara", "Режим камеры"),
			info = w("The camera a mission starts with. The camera key switches in a mission.", "A câmera com que a missão começa. A tecla da câmera troca durante a missão.", "任务开始时使用的镜头。任务中可用镜头键切换。", "La caméra au début d'une mission. La touche de caméra en change pendant la mission.", "La cámara con la que empieza una misión. La tecla de cámara la cambia en la misión.", "Камера в начале миссии. Клавиша камеры переключает её во время миссии."),
			choices = {
				default = w("Default", "Padrão", "默认", "Par défaut", "Predeterminada", "Стандартная"),
				third = w("Third person", "Terceira pessoa", "第三人称", "Troisième personne", "Tercera persona", "От третьего лица"),
				first = w("First person", "Primeira pessoa", "第一人称", "Première personne", "Primera persona", "От первого лица"),
			},
		},
		look_speed = {
			label = w("Look sensitivity", "Sensibilidade da câmera", "视角灵敏度", "Sensibilité de la caméra", "Sensibilidad de la cámara", "Чувствительность обзора"),
			info = w("How fast the camera turns with the mouse or the right stick.", "A velocidade com que a câmera gira com o mouse ou o analógico direito.", "用鼠标或右摇杆转动镜头的速度。", "La vitesse à laquelle la caméra tourne avec la souris ou le stick droit.", "La velocidad con la que gira la cámara con el ratón o el stick derecho.", "Скорость поворота камеры мышью или правым стиком."),
		},
		invert_y = {
			label = w("Invert vertical look", "Inverter eixo vertical", "反转垂直视角", "Inverser l'axe vertical", "Invertir eje vertical", "Инвертировать вертикальный обзор"),
			info = w("Moving the mouse up looks down.", "Mover o mouse para cima olha para baixo.", "鼠标向上移动时向下看。", "Déplacer la souris vers le haut regarde vers le bas.", "Mover el ratón hacia arriba mira hacia abajo.", "Движение мыши вверх опускает взгляд."),
		},
		shoulder = {
			label = w("Shoulder", "Ombro", "肩部", "Épaule", "Hombro", "Плечо"),
			info = w("The side of the Helldiver the camera sits on.", "O lado do Helldiver em que a câmera fica.", "镜头位于 Helldiver 的哪一侧。", "Le côté du Helldiver où se place la caméra.", "El lado del Helldiver en el que se coloca la cámara.", "Сторона Helldiver, с которой стоит камера."),
			choices = {
				right = w("Right", "Direito", "右", "Droite", "Derecho", "Правое"),
				left = w("Left", "Esquerdo", "左", "Gauche", "Izquierdo", "Левое"),
			},
		},
		foot_distance = {
			label = w("Distance on foot (m)", "Distância a pé (m)", "步行距离（米）", "Distance à pied (m)", "Distancia a pie (m)", "Расстояние пешком (м)"),
			info = w("Metres between the camera and the Helldiver on foot.", "Metros entre a câmera e o Helldiver a pé.", "步行时镜头与 Helldiver 之间的米数。", "Mètres entre la caméra et le Helldiver à pied.", "Metros entre la cámara y el Helldiver a pie.", "Метры между камерой и Helldiver, когда он пешком."),
		},
		side_distance = {
			label = w("Camera sideways distance (m)", "Distância lateral da câmera (m)", "镜头横向距离（米）", "Distance latérale de la caméra (m)", "Distancia lateral de la cámara (m)", "Боковое смещение камеры (м)"),
			info = w("Metres between the camera and the shoulder, to the side.", "Metros entre a câmera e o ombro, para o lado.", "镜头与肩部之间的横向米数。", "Mètres entre la caméra et l'épaule, sur le côté.", "Metros entre la cámara y el hombro, hacia el lado.", "Метры между камерой и плечом в сторону."),
		},
		hide_stowed_support = {
			label = w("Hide stowed support weapon", "Ocultar arma de suporte guardada", "隐藏收起的支援武器", "Masquer l'arme de soutien rangée", "Ocultar el arma de apoyo guardada", "Скрывать убранное оружие поддержки"),
			info = w("The support weapon on the back is hidden while another weapon is in hand.", "A arma de suporte nas costas fica oculta enquanto outra arma está na mão.", "手持其他武器时，隐藏背上的支援武器。", "L'arme de soutien dans le dos est masquée quand une autre arme est en main.", "El arma de apoyo de la espalda se oculta mientras hay otra arma en la mano.", "Оружие поддержки за спиной скрыто, пока в руках другое оружие."),
		},
		scroll_distance = {
			label = w("Scroll camera distance", "Distância da câmera pela roda", "滚轮调节镜头距离", "Distance de caméra à la molette", "Distancia de cámara con la rueda", "Расстояние камеры колесом"),
			info = w("The mouse wheel moves the camera closer or farther instead of switching weapons.", "A roda do mouse aproxima ou afasta a câmera em vez de trocar de arma.", "鼠标滚轮用于拉近或拉远镜头，而不是切换武器。", "La molette rapproche ou éloigne la caméra au lieu de changer d'arme.", "La rueda del ratón acerca o aleja la cámara en vez de cambiar de arma.", "Колесо мыши приближает или отдаляет камеру вместо смены оружия."),
		},
		foot_fov = {
			label = w("Field of view on foot (degrees)", "Campo de visão a pé (graus)", "步行视野（度）", "Champ de vision à pied (degrés)", "Campo de visión a pie (grados)", "Поле зрения пешком (градусы)"),
			info = w("Vertical field of view on foot.", "Campo de visão vertical a pé.", "步行时的垂直视野。", "Champ de vision vertical à pied.", "Campo de visión vertical a pie.", "Вертикальный угол обзора пешком."),
		},
		camera_height = {
			label = w("Overall camera height (m)", "Altura geral da câmera (m)", "镜头整体高度（米）", "Hauteur générale de la caméra (m)", "Altura general de la cámara (m)", "Общая высота камеры (м)"),
			info = w("Raises or lowers the camera everywhere.", "Sobe ou desce a câmera em todos os casos.", "在所有情况下升高或降低镜头。", "Monte ou descend la caméra partout.", "Sube o baja la cámara en todos los casos.", "Поднимает или опускает камеру везде."),
		},
		ship_distance = {
			label = w("Distance on the Super Destroyer (m)", "Distância no Super Destroyer (m)", "Super Destroyer 上的距离（米）", "Distance sur le Super Destroyer (m)", "Distancia en el Super Destroyer (m)", "Расстояние на Super Destroyer (м)"),
			info = w("Metres between the camera and the Helldiver on the Super Destroyer.", "Metros entre a câmera e o Helldiver no Super Destroyer.", "在 Super Destroyer 上镜头与 Helldiver 之间的米数。", "Mètres entre la caméra et le Helldiver sur le Super Destroyer.", "Metros entre la cámara y el Helldiver en el Super Destroyer.", "Метры между камерой и Helldiver на Super Destroyer."),
		},
		first_person_fov = {
			label = w("Field of view (degrees)", "Campo de visão (graus)", "视野（度）", "Champ de vision (degrés)", "Campo de visión (grados)", "Поле зрения (градусы)"),
			info = w("Vertical field of view in first person. The size of the weapon on the screen stays the same.", "Campo de visão vertical em primeira pessoa. A arma mantém o tamanho na tela.", "第一人称的垂直视野。武器在屏幕上的大小不变。", "Champ de vision vertical à la première personne. L'arme garde sa taille à l'écran.", "Campo de visión vertical en primera persona. El arma mantiene su tamaño en la pantalla.", "Вертикальное поле зрения от первого лица. Размер оружия на экране не меняется."),
		},
		first_person_arms = {
			label = w("Arms and weapon", "Braços e arma", "手臂和武器", "Bras et arme", "Brazos y arma", "Руки и оружие"),
			info = w("Shows the arms and the weapon in first person.", "Mostra os braços e a arma em primeira pessoa.", "在第一人称中显示手臂和武器。", "Affiche les bras et l'arme à la première personne.", "Muestra los brazos y el arma en primera persona.", "Показывает руки и оружие от первого лица."),
		},
		first_person_weapon_size = {
			label = w("Weapon size", "Tamanho da arma", "武器大小", "Taille de l'arme", "Tamaño del arma", "Размер оружия"),
			info = w("How large the weapon is on the screen. 1 is the size each weapon was tuned for.", "O tamanho da arma na tela. 1 é o tamanho ajustado para cada arma.", "武器在屏幕上的大小。1 为每件武器的标准大小。", "La taille de l'arme à l'écran. 1 est la taille réglée pour chaque arme.", "El tamaño del arma en la pantalla. 1 es el tamaño ajustado para cada arma.", "Размер оружия на экране. 1: размер, подобранный для каждого оружия."),
		},
		first_person_sights = {
			label = w("Aim down sights", "Mirar pela mira da arma", "举枪瞄准", "Viser avec l'arme", "Apuntar con la mira", "Прицеливание через прицел"),
			info = w("Aiming raises the weapon to the eye and zooms in a little. Off, the weapon stays at the hip.", "Mirar leva a arma ao olho e aproxima um pouco a visão. Desligado, a arma fica no quadril.", "瞄准时将武器举到眼前并略微放大。关闭时武器保持在腰间。", "Viser lève l'arme à l'œil et zoome un peu. Désactivé, l'arme reste à la hanche.", "Apuntar levanta el arma hasta el ojo y acerca un poco la vista. Desactivado, el arma se queda en la cadera.", "При прицеливании оружие поднимается к глазу, а вид немного приближается. Если выключено, оружие остаётся у бедра."),
		},
		first_person_scopes = {
			label = w("Scopes", "Lunetas", "瞄准镜", "Lunettes", "Miras telescópicas", "Оптические прицелы"),
			info = w("Weapons with a scope zoom in through it while aiming.", "Armas com luneta ampliam a visão por ela ao mirar.", "带瞄准镜的武器在瞄准时通过瞄准镜放大。", "Les armes à lunette zooment à travers elle en visée.", "Las armas con mira telescópica amplían la vista a través de ella al apuntar.", "Оружие с оптикой при прицеливании приближает вид через неё."),
		},
		first_person_head_bob = {
			label = w("Head movement", "Movimento da cabeça", "头部晃动", "Mouvement de la tête", "Movimiento de la cabeza", "Движение головы"),
			info = w("How much the view moves with each step. 0 keeps it still.", "O quanto a visão se move a cada passo. 0 a mantém parada.", "每走一步时视角移动的程度。0 表示不动。", "À quel point la vue bouge à chaque pas. 0 la garde immobile.", "Cuánto se mueve la vista con cada paso. 0 la deja quieta.", "Насколько вид движется с каждым шагом. 0: неподвижен."),
		},
		first_person_weapon_bob = {
			label = w("Weapon movement", "Movimento da arma", "武器晃动", "Mouvement de l'arme", "Movimiento del arma", "Движение оружия"),
			info = w("How much the weapon moves with each step and with the breath.", "O quanto a arma se move a cada passo e com a respiração.", "武器随步伐和呼吸移动的程度。", "À quel point l'arme bouge à chaque pas et avec le souffle.", "Cuánto se mueve el arma con cada paso y con la respiración.", "Насколько оружие движется с каждым шагом и дыханием."),
		},
		first_person_weapon_sway = {
			label = w("Weapon sway", "Balanço da arma", "武器摆动", "Balancement de l'arme", "Balanceo del arma", "Раскачивание оружия"),
			info = w("How far the weapon trails behind a turn of the view.", "O quanto a arma se atrasa quando a visão gira.", "转动视角时武器滞后的程度。", "À quel point l'arme traîne derrière un mouvement de la vue.", "Cuánto se retrasa el arma al girar la vista.", "Насколько оружие отстаёт при повороте взгляда."),
		},
		first_person_recoil = {
			label = w("Weapon recoil", "Recuo da arma", "武器后坐力", "Recul de l'arme", "Retroceso del arma", "Отдача оружия"),
			info = w("How far each shot kicks the weapon. Where shots land stays the same.", "O quanto cada tiro empurra a arma. O ponto de impacto não muda.", "每次射击时武器后退的程度。不影响弹着点。", "À quel point chaque tir repousse l'arme. Le point d'impact ne change pas.", "Cuánto empuja cada disparo el arma. El punto de impacto no cambia.", "Насколько каждый выстрел отбрасывает оружие. Точка попадания не меняется."),
		},
		first_person_shake = {
			label = w("First person shake", "Tremor em primeira pessoa", "第一人称震动", "Tremblement à la première personne", "Temblor en primera persona", "Тряска от первого лица"),
			info = w("How much shots, reloads, hits and landings shake the view.", "O quanto tiros, recargas, golpes e aterrissagens fazem tremer a visão.", "射击、装填、近战和落地造成的视角震动程度。", "À quel point tirs, rechargements, coups et atterrissages font trembler la vue.", "Cuánto hacen temblar la vista disparos, recargas, golpes y aterrizajes.", "Насколько выстрелы, перезарядка, удары и приземления трясут вид."),
			choices = {
				off = w("Off", "Desligado", "关", "Désactivé", "Desactivado", "Выкл."),
				weak = w("Weak", "Fraco", "弱", "Faible", "Débil", "Слабая"),
				medium = w("Medium", "Médio", "中", "Moyen", "Medio", "Средняя"),
				strong = w("Strong", "Forte", "强", "Fort", "Fuerte", "Сильная"),
			},
		},
		first_person_height = {
			label = w("Eye height (m)", "Altura dos olhos (m)", "眼睛高度（米）", "Hauteur des yeux (m)", "Altura de los ojos (m)", "Высота глаз (м)"),
			info = w("Meters the camera sits above the middle of the head.", "Metros da câmera acima do meio da cabeça.", "镜头高于头部中心的米数。", "Mètres de la caméra au-dessus du milieu de la tête.", "Metros de la cámara por encima del centro de la cabeza.", "На сколько метров камера выше середины головы."),
		},
		first_person_forward = {
			label = w("Eye forward (m)", "Olhos à frente (m)", "眼睛前移（米）", "Yeux vers l'avant (m)", "Ojos hacia delante (m)", "Глаза вперёд (м)"),
			info = w("Meters the camera sits in front of the head.", "Metros da câmera à frente da cabeça.", "镜头位于头部前方的米数。", "Mètres de la caméra devant la tête.", "Metros de la cámara por delante de la cabeza.", "На сколько метров камера впереди головы."),
		},
		first_person_side = {
			label = w("Eye side (m)", "Olhos ao lado (m)", "眼睛侧移（米）", "Yeux de côté (m)", "Ojos a un lado (m)", "Глаза вбок (м)"),
			info = w("Meters the camera sits to the right of the head. Below 0, to the left.", "Metros da câmera à direita da cabeça. Abaixo de 0, à esquerda.", "镜头位于头部右侧的米数。小于 0 时在左侧。", "Mètres de la caméra à droite de la tête. En dessous de 0, à gauche.", "Metros de la cámara a la derecha de la cabeza. Por debajo de 0, a la izquierda.", "На сколько метров камера правее головы. Меньше 0: левее."),
		},
		hellpod_camera = {
			label = w("Hellpod camera", "Câmera do Hellpod", "Hellpod 镜头", "Caméra du Hellpod", "Cámara del Hellpod", "Камера Hellpod"),
			info = w("The camera rides down above the Hellpod when the Helldiver drops in.", "A câmera desce acima do Hellpod quando o Helldiver é lançado.", "Helldiver 空降时，镜头跟在 Hellpod 上方下降。", "La caméra descend au-dessus du Hellpod quand le Helldiver est largué.", "La cámara baja sobre el Hellpod cuando el Helldiver es lanzado.", "Камера спускается над Hellpod при высадке Helldiver."),
		},
		dive_camera = {
			label = w("Dive camera", "Câmera de mergulho", "扑倒镜头", "Caméra de plongeon", "Cámara de zambullida", "Камера прыжка"),
			info = w("The camera comes down during a dive.", "A câmera desce durante um mergulho.", "飞扑时镜头降低。", "La caméra descend pendant un plongeon.", "La cámara baja durante una zambullida.", "Камера опускается во время прыжка."),
		},
		downed_camera = {
			label = w("Downed camera", "Câmera quando caído", "倒地镜头", "Caméra à terre", "Cámara al ser derribado", "Камера в нокдауне"),
			info = w("The camera sits low and farther back while the Helldiver is down.", "A câmera fica baixa e mais afastada enquanto o Helldiver está caído.", "Helldiver 倒地时，镜头更低更远。", "La caméra est basse et plus en retrait quand le Helldiver est à terre.", "La cámara queda baja y más atrás mientras el Helldiver está derribado.", "Камера стоит низко и дальше, пока Helldiver сбит с ног."),
		},
		death_cam = {
			label = w("Death cam", "Câmera de morte", "死亡镜头", "Caméra de mort", "Cámara de muerte", "Камера смерти"),
			info = w("After a death the camera stays on the body, then follows an ally.", "Após a morte, a câmera fica no corpo e depois segue um aliado.", "死亡后镜头先停在身体上，然后跟随队友。", "Après la mort, la caméra reste sur le corps, puis suit un allié.", "Tras una muerte, la cámara se queda en el cuerpo y luego sigue a un aliado.", "После смерти камера остаётся на теле, затем следует за союзником."),
		},
		extraction_camera = {
			label = w("Extraction camera", "Câmera de extração", "撤离镜头", "Caméra d'extraction", "Cámara de extracción", "Камера эвакуации"),
			info = w("The camera rides the shuttle out after extraction.", "A câmera acompanha a nave na saída após a extração.", "撤离后镜头跟随飞船离开。", "La caméra accompagne la navette après l'extraction.", "La cámara acompaña a la lanzadera tras la extracción.", "После эвакуации камера улетает вместе с шаттлом."),
		},
		camera_shake = {
			label = w("Camera shake strength", "Intensidade do tremor de câmera", "镜头震动强度", "Force du tremblement de caméra", "Intensidad del temblor de cámara", "Сила тряски камеры"),
			info = w("How much explosions, impacts and the Hellpod landing shake the camera.", "Quanto explosões, impactos e o pouso do Hellpod tremem a câmera.", "爆炸、撞击和 Hellpod 着陆使镜头震动的程度。", "À quel point les explosions, les impacts et l'atterrissage du Hellpod secouent la caméra.", "Cuánto sacuden la cámara las explosiones, los impactos y el aterrizaje del Hellpod.", "Насколько взрывы, удары и посадка Hellpod трясут камеру."),
			choices = {
				off = w("Off", "Desligado", "关", "Désactivé", "Desactivado", "Выкл."),
				weak = w("Weak", "Fraco", "弱", "Faible", "Débil", "Слабая"),
				medium = w("Medium", "Médio", "中", "Moyen", "Medio", "Средняя"),
				strong = w("Strong", "Forte", "强", "Fort", "Fuerte", "Сильная"),
			},
		},
		explosion_kick = {
			label = w("Explosion kick", "Impacto de explosão", "爆炸冲击", "Secousse d'explosion", "Sacudida de explosión", "Толчок от взрыва"),
			info = w("Explosions nearby knock the camera. Follows the shake strength.", "Explosões próximas empurram a câmera. Segue a força do tremor.", "附近的爆炸会冲击镜头。强度随镜头震动设置。", "Les explosions proches bousculent la caméra. Suit la force des secousses.", "Las explosiones cercanas golpean la cámara. Sigue la fuerza de la sacudida.", "Взрывы рядом толкают камеру. Зависит от силы тряски."),
		},
		vehicle_distance = {
			label = w("Vehicle camera distance (m)", "Distância da câmera em veículos (m)", "载具镜头距离（米）", "Distance de caméra en véhicule (m)", "Distancia de cámara en vehículos (m)", "Расстояние камеры в технике (м)"),
			info = w("Metres between the camera and the vehicle.", "Metros entre a câmera e o veículo.", "镜头与载具之间的米数。", "Mètres entre la caméra et le véhicule.", "Metros entre la cámara y el vehículo.", "Метры между камерой и техникой."),
		},
		vehicle_fov = {
			label = w("Vehicle field of view (degrees)", "Campo de visão em veículos (graus)", "载具视野（度）", "Champ de vision en véhicule (degrés)", "Campo de visión en vehículos (grados)", "Поле зрения в технике (градусы)"),
			info = w("Vertical field of view in a vehicle.", "Campo de visão vertical em um veículo.", "载具中的垂直视野。", "Champ de vision vertical dans un véhicule.", "Campo de visión vertical en un vehículo.", "Вертикальный угол обзора в технике."),
		},
		throw_arc = {
			label = w("Throw arc", "Arco de arremesso", "投掷弧线", "Arc de lancer", "Arco de lanzamiento", "Дуга броска"),
			info = w("A dashed line shows where a held grenade or stratagem ball, or an aimed Rumbler or Obliterator shell, would fly.", "Uma linha tracejada mostra por onde voaria a granada ou esfera de estratagema na mão, ou o projétil do Rumbler ou Obliterator na mira.", "虚线显示手中的手雷或战略配备信标，以及瞄准中的 Rumbler 或 Obliterator 炮弹的飞行路线。", "Une ligne pointillée montre la trajectoire de la grenade ou balise de stratagème en main, ou d'un obus de Rumbler ou d'Obliterator visé.", "Una línea discontinua muestra por dónde volaría la granada o esfera de estratagema en la mano, o el proyectil apuntado del Rumbler u Obliterator.", "Пунктир показывает путь гранаты или маяка стратагемы в руке, а также снаряда Rumbler или Obliterator при прицеливании."),
		},
		weapon_ergonomics = {
			label = w("Weapon ergonomics", "Ergonomia das armas", "武器人体工学", "Ergonomie des armes", "Ergonomía de las armas", "Эргономика оружия"),
			info = w("Shots leave along the weapon, which swings onto the crosshair. Off, shots go straight to the crosshair.", "Os tiros saem na direção da arma, que gira até a mira. Desligado, vão direto para a mira.", "子弹沿武器方向射出，武器会转向准星。关闭时子弹直接飞向准星。", "Les tirs partent dans l'axe de l'arme, qui rejoint le réticule. Désactivé, ils vont droit au réticule.", "Los disparos salen en la dirección del arma, que gira hacia la mira. Desactivado, van directos a la mira.", "Выстрелы идут вдоль оружия, которое поворачивается к прицелу. Если выключено, они летят прямо в прицел."),
		},
		aim_pose = {
			label = w("Weapon follows aim", "Arma segue a mira", "武器跟随瞄准", "L'arme suit la visée", "El arma sigue la puntería", "Оружие следует за прицелом"),
			info = w("The Helldiver bends up or down so the weapon points at the crosshair.", "O Helldiver se inclina para cima ou para baixo para apontar a arma para a mira.", "Helldiver 会上下弯身，使武器指向准星。", "Le Helldiver se penche vers le haut ou le bas pour pointer l'arme vers le réticule.", "El Helldiver se inclina hacia arriba o abajo para que el arma apunte a la mira.", "Helldiver наклоняется вверх или вниз, чтобы оружие смотрело на прицел."),
		},
		ammo_bar = {
			label = w("Ammo bar", "Barra de munição", "弹药条", "Barre de munitions", "Barra de munición", "Полоса боеприпасов"),
			info = w("A short arc by the crosshair shows the magazine, laser heat or arc charge.", "Um arco curto perto da mira mostra o carregador, o calor do laser ou a carga do arco.", "准星旁的短弧线显示弹匣、激光热量或电弧充能。", "Un petit arc près du réticule montre le chargeur, la chaleur du laser ou la charge de l'arc.", "Un arco corto junto a la mira muestra el cargador, el calor del láser o la carga del arco.", "Короткая дуга у прицела показывает магазин, нагрев лазера или заряд дуги."),
		},
		ammo_bar_position = {
			label = w("Ammo bar position", "Posição da barra de munição", "弹药条位置", "Position de la barre de munitions", "Posición de la barra de munición", "Положение полосы боеприпасов"),
			info = w("Where the ammo bar sits around the crosshair.", "Onde a barra de munição fica ao redor da mira.", "弹药条在准星周围的位置。", "L'endroit de la barre de munitions autour du réticule.", "Dónde se sitúa la barra de munición alrededor de la mira.", "Где вокруг прицела стоит полоса боеприпасов."),
			choices = {
				top = w("Top", "Em cima", "上方", "En haut", "Arriba", "Сверху"),
				bottom = w("Bottom", "Embaixo", "下方", "En bas", "Abajo", "Снизу"),
				oppose = w("Opposite the Helldiver", "Do lado oposto ao Helldiver", "Helldiver 的对侧", "À l'opposé du Helldiver", "En el lado opuesto al Helldiver", "Напротив Helldiver"),
				same = w("Same side as the Helldiver", "Do mesmo lado do Helldiver", "与 Helldiver 同侧", "Du même côté que le Helldiver", "En el mismo lado que el Helldiver", "С той же стороны, что Helldiver"),
			},
		},
		ammo_bar_curved = {
			label = w("Curved ammo bar", "Barra de munição curva", "弯曲弹药条", "Barre de munitions courbe", "Barra de munición curva", "Изогнутая полоса боеприпасов"),
			info = w("On, the bar curves around the crosshair. Off, it is straight.", "Ligado, a barra se curva ao redor da mira. Desligado, é reta.", "开启时弹药条围绕准星弯曲，关闭时为直线。", "Activé, la barre se courbe autour du réticule. Désactivé, elle est droite.", "Activado, la barra se curva alrededor de la mira. Desactivado, es recta.", "Если включено, полоса огибает прицел. Если выключено, она прямая."),
		},
		ammo_bar_scale = {
			label = w("Ammo bar scale", "Escala da barra de munição", "弹药条缩放", "Échelle de la barre de munitions", "Escala de la barra de munición", "Масштаб полосы боеприпасов"),
			info = w("The size of the ammo bar and how far it sits from the crosshair.", "O tamanho da barra de munição e a distância dela até a mira.", "弹药条的大小及其与准星的距离。", "La taille de la barre de munitions et sa distance au réticule.", "El tamaño de la barra de munición y su distancia a la mira.", "Размер полосы боеприпасов и расстояние до прицела."),
		},
		ammo_bar_length = {
			label = w("Ammo bar length", "Comprimento da barra de munição", "弹药条长度", "Longueur de la barre de munitions", "Longitud de la barra de munición", "Длина полосы боеприпасов"),
			info = w("How long the ammo bar is, times the default length.", "O comprimento da barra de munição, em vezes o padrão.", "弹药条的长度，为默认长度的倍数。", "La longueur de la barre de munitions, en multiple de la longueur par défaut.", "El largo de la barra de munición, en veces el largo predeterminado.", "Длина полосы боеприпасов относительно обычной."),
		},
		compass = {
			label = w("Compass", "Bússola", "指南针", "Boussole", "Brújula", "Компас"),
			info = w("A compass at the top of the screen with objectives and map markers.", "Uma bússola no topo da tela com objetivos e marcadores do mapa.", "屏幕上方的指南针，显示目标和地图标记。", "Une boussole en haut de l'écran avec les objectifs et les marqueurs de la carte.", "Una brújula en la parte superior de la pantalla con objetivos y marcas del mapa.", "Компас вверху экрана с целями и метками карты."),
		},
		compass_width = {
			label = w("Compass width", "Largura da bússola", "指南针长度", "Largeur de la boussole", "Anchura de la brújula", "Ширина компаса"),
			info = w("How wide the compass is.", "A largura da bússola.", "指南针的长度。", "La largeur de la boussole.", "El ancho de la brújula.", "Ширина компаса."),
			choices = {
				short = w("Short", "Curta", "短", "Courte", "Corta", "Короткий"),
				medium = w("Medium", "Média", "中", "Moyenne", "Media", "Средний"),
				wide = w("Wide", "Larga", "长", "Large", "Ancha", "Широкий"),
			},
		},
		compass_opacity = {
			label = w("Compass background opacity", "Opacidade do fundo da bússola", "指南针背景不透明度", "Opacité du fond de la boussole", "Opacidad del fondo de la brújula", "Непрозрачность фона компаса"),
			info = w("How solid the panel behind the compass is.", "O quanto o painel atrás da bússola é opaco.", "指南针背后面板的不透明度。", "L'opacité du panneau derrière la boussole.", "Lo opaco que es el panel detrás de la brújula.", "Насколько плотная панель за компасом."),
		},
		compass_angle = {
			label = w("Show view angle", "Mostrar ângulo de visão", "显示视角角度", "Afficher l'angle de vue", "Mostrar ángulo de visión", "Показывать угол обзора"),
			info = w("The middle line of the compass and the heading in degrees.", "A linha do meio da bússola e a direção em graus.", "指南针中间的线和以度为单位的朝向。", "La ligne au centre de la boussole et le cap en degrés.", "La línea central de la brújula y el rumbo en grados.", "Средняя линия компаса и курс в градусах."),
		},
		pings = {
			label = w("Pings", "Marcações", "标记", "Marquages", "Marcas", "Метки"),
			info = w("The ping key marks what the crosshair is on for the squad.", "A tecla de marcação marca para o esquadrão o que está na mira.", "标记键为小队标记准星所指之处。", "La touche de marquage montre à l'escouade ce qui est sous le réticule.", "La tecla de marcar señala al escuadrón lo que está en la mira.", "Клавиша метки отмечает для отряда то, на что наведён прицел."),
		},
		ping_pad = {
			label = w("Ping controller button", "Botão de marcação no controle", "手柄标记按键", "Bouton de marquage à la manette", "Botón de marcar del mando", "Кнопка метки на геймпаде"),
			info = w("Held for a moment, it pings. On the d-pad it takes the place of the callout of that direction.", "Segurado por um momento, marca. No direcional, ocupa o lugar da fala daquela direção.", "按住片刻即可标记。使用方向键时，会取代该方向的语音。", "Maintenu un instant, il marque. Sur la croix, il remplace la réplique de cette direction.", "Mantenido un momento, marca. En la cruceta, ocupa el lugar de la frase de esa dirección.", "При коротком удержании ставит метку. На крестовине заменяет реплику этого направления."),
			choices = {
				d_down = w("D-Pad Down", "Direcional para baixo", "方向键下", "Croix : bas", "Cruceta abajo", "Крестовина вниз"),
				d_left = w("D-Pad Left", "Direcional para a esquerda", "方向键左", "Croix : gauche", "Cruceta izquierda", "Крестовина влево"),
				d_right = w("D-Pad Right", "Direcional para a direita", "方向键右", "Croix : droite", "Cruceta derecha", "Крестовина вправо"),
				d_up = w("D-Pad Up", "Direcional para cima", "方向键上", "Croix : haut", "Cruceta arriba", "Крестовина вверх"),
				right_thumb = w("Right stick click", "Clique do analógico direito", "按下右摇杆", "Clic du stick droit", "Clic del stick derecho", "Нажатие правого стика"),
				off = w("Off", "Desligado", "关闭", "Désactivé", "Desactivado", "Выкл."),
			},
		},
		radar = {
			label = w("Enemy indicators", "Indicadores de inimigos", "敌人指示器", "Indicateurs d'ennemis", "Indicadores de enemigos", "Индикаторы врагов"),
			info = w("A ring around the crosshair shows enemies close by on the sides and behind.", "Um anel ao redor da mira mostra inimigos próximos dos lados e atrás.", "准星周围的圆环显示两侧和身后附近的敌人。", "Un anneau autour du réticule montre les ennemis proches sur les côtés et derrière.", "Un anillo alrededor de la mira muestra los enemigos cercanos a los lados y detrás.", "Кольцо вокруг прицела показывает врагов рядом по бокам и сзади."),
		},
		radar_range = {
			label = w("Enemy indicator range (m)", "Alcance dos indicadores de inimigos (m)", "敌人指示器范围（米）", "Portée des indicateurs d'ennemis (m)", "Alcance de los indicadores de enemigos (m)", "Дальность индикаторов врагов (м)"),
			info = w("How close an enemy must be to show on the ring.", "A que distância um inimigo precisa estar para aparecer no anel.", "敌人多近时会显示在圆环上。", "La distance à laquelle un ennemi apparaît sur l'anneau.", "Lo cerca que debe estar un enemigo para aparecer en el anillo.", "Насколько близко должен быть враг, чтобы появиться на кольце."),
		},
		edge_markers = {
			label = w("Edge markers", "Marcadores na borda", "边缘标记", "Marqueurs en bord d'écran", "Marcadores en el borde", "Маркеры у края экрана"),
			info = w("Stratagem beacons out of view show at the edge of the screen.", "Sinalizadores de estratagema fora de vista aparecem na borda da tela.", "视野外的战略配备信标显示在屏幕边缘。", "Les balises de stratagème hors de vue apparaissent au bord de l'écran.", "Las balizas de estratagema fuera de la vista aparecen en el borde de la pantalla.", "Маяки стратагем вне поля зрения видны у края экрана."),
		},
		beacon_icon = {
			label = w("Stratagem beacon icon", "Ícone do sinalizador de estratagema", "战略配备信标图标", "Icône des balises de stratagème", "Icono de la baliza de estratagema", "Значок маяка стратагемы"),
			info = w("The crosshair on a beacon's beam shows the stratagem's icon there.", "A mira no feixe de um sinalizador mostra ali o ícone do estratagema.", "准星对准信标光束时，会在那里显示战略配备图标。", "Le réticule sur le faisceau d'une balise y montre l'icône du stratagème.", "La mira sobre el haz de una baliza muestra allí el icono de la estratagema.", "Прицел на луче маяка показывает там значок стратагемы."),
		},
		names_above = {
			label = w("Names above heads", "Nomes acima das cabeças", "头顶显示名字", "Noms au-dessus des têtes", "Nombres sobre las cabezas", "Имена над головами"),
			info = w("Name cards of players show above their heads.", "Os cartões com o nome dos jogadores aparecem acima da cabeça deles.", "玩家的名牌显示在头顶上方。", "Les noms des joueurs s'affichent au-dessus de leur tête.", "Las tarjetas con el nombre de los jugadores aparecen sobre su cabeza.", "Имена игроков видны над их головами."),
		},
		hud_on_map = {
			label = w("HUD on the map", "HUD no mapa", "地图上的 HUD", "HUD sur la carte", "HUD en el mapa", "HUD на карте"),
			info = w("The mod's HUD stays on screen while the map is open.", "O HUD do mod continua na tela enquanto o mapa está aberto.", "打开地图时，本模组的 HUD 保留在屏幕上。", "Le HUD du mod reste à l'écran quand la carte est ouverte.", "El HUD del mod sigue en pantalla mientras el mapa está abierto.", "HUD мода остаётся на экране, пока открыта карта."),
		},
		hit_indicators = {
			label = w("Hurt indicator", "Indicador de dano recebido", "受击指示器", "Indicateur de dégâts subis", "Indicador de daño recibido", "Индикатор попаданий"),
			info = w("A bar near the crosshair points to where a hit came from.", "Uma barra perto da mira aponta de onde veio o golpe.", "准星附近的短条指向伤害来源。", "Une barre près du réticule indique d'où vient un coup.", "Una barra cerca de la mira señala de dónde vino un golpe.", "Полоска у прицела показывает, откуда пришёл удар."),
		},
		hurt_feedback = {
			label = w("Hurt feedback", "Reação ao dano", "受伤效果", "Retour de dégâts", "Respuesta al daño", "Отклик на урон"),
			info = w("The screen edges flash red and the camera shakes on a hit.", "As bordas da tela piscam em vermelho e a câmera treme ao levar dano.", "受到伤害时屏幕边缘闪红，镜头震动。", "Les bords de l'écran clignotent en rouge et la caméra tremble à chaque coup.", "Los bordes de la pantalla parpadean en rojo y la cámara tiembla al recibir un golpe.", "При ударе края экрана вспыхивают красным и камера трясётся."),
		},
		alarm_effect = {
			label = w("Alarm effect", "Efeito de alarme", "警报效果", "Effet d'alarme", "Efecto de alarma", "Эффект тревоги"),
			info = w("An alarm pulses the screen edges red instead of the game's overlay.", "Um alarme pulsa as bordas da tela em vermelho em vez do efeito do jogo.", "警报时屏幕边缘闪现红色，取代游戏原有的效果。", "Une alarme fait pulser les bords de l'écran en rouge au lieu de l'effet du jeu.", "Una alarma hace parpadear en rojo los bordes de la pantalla en lugar del efecto del juego.", "При тревоге края экрана пульсируют красным вместо эффекта игры."),
		},
		reduce_fog = {
			label = w("Reduce fog", "Reduzir neblina", "减少雾气", "Réduire le brouillard", "Reducir niebla", "Уменьшить туман"),
			info = w("How fast the fog builds up with distance. 1 is the game's fog, 0 no fog.", "A rapidez com que a névoa aumenta com a distância. 1 é a névoa do jogo, 0 é sem névoa.", "雾随距离变浓的速度。1 为游戏原有的雾，0 为无雾。", "La vitesse à laquelle le brouillard s'épaissit avec la distance. 1 : celui du jeu, 0 : aucun.", "La rapidez con la que la niebla aumenta con la distancia. 1 es la del juego, 0 sin niebla.", "Как быстро туман сгущается с расстоянием. 1: туман игры, 0: без тумана."),
		},
		depth_of_field = {
			label = w("Depth of field", "Profundidade de campo", "景深", "Profondeur de champ", "Profundidad de campo", "Глубина резкости"),
			info = w("Which part of the picture stays sharp.", "Qual parte da imagem fica nítida.", "画面的哪一部分保持清晰。", "La partie de l'image qui reste nette.", "Qué parte de la imagen queda nítida.", "Какая часть изображения остаётся резкой."),
			choices = {
				game = w("Game default", "Padrão do jogo", "游戏默认", "Par défaut du jeu", "Predeterminada del juego", "Как в игре"),
				helldiver = w("Focus on the Helldiver", "Foco no Helldiver", "对焦 Helldiver", "Mise au point sur le Helldiver", "Enfoque en el Helldiver", "Фокус на Helldiver"),
				off = w("Off", "Desligado", "关", "Désactivée", "Desactivada", "Выкл."),
			},
		},
		far_view = {
			label = w("Long view distance", "Distância de visão longa", "远视距", "Longue distance d'affichage", "Distancia de visión larga", "Большая дальность обзора"),
			info = w("The view and the detail of distant models reach farther.", "A visão e o detalhe dos modelos distantes vão mais longe.", "视野和远处模型的细节距离更远。", "La vue et le détail des modèles lointains portent plus loin.", "La vista y el detalle de los modelos lejanos llegan más lejos.", "Обзор и детали дальних моделей видны дальше."),
		},
		sky_ship = {
			label = w("Ship in the sky", "Nave no céu", "空中的战舰", "Vaisseau dans le ciel", "Nave en el cielo", "Корабль в небе"),
			info = w("The Super Destroyer hangs in the sky during a mission.", "O Super Destroyer fica no céu durante a missão.", "任务期间 Super Destroyer 停在空中。", "Le Super Destroyer reste dans le ciel pendant une mission.", "El Super Destroyer permanece en el cielo durante la misión.", "Super Destroyer висит в небе во время миссии."),
		},
		eagle_flybys = {
			label = w("Eagle-1 flybys", "Sobrevoos da Eagle-1", "飞鹰一号飞越", "Passages d'Eagle-1", "Pasadas de Eagle-1", "Пролёты Eagle-1"),
			info = w("Eagle-1 flies over airstrikes, napalm strikes, strafing runs and dive bombs.", "A Eagle-1 sobrevoa ataques aéreos, de napalm, rasantes e bombas de mergulho.", "Eagle-1 会飞过空袭、凝固汽油弹、扫射和俯冲轰炸的地点。", "Eagle-1 survole les frappes aériennes, au napalm, les mitraillages et les bombes en piqué.", "Eagle-1 sobrevuela los ataques aéreos, de napalm, las ráfagas y las bombas en picado.", "Eagle-1 пролетает над авиаударами, напалмом, обстрелами и бомбами с пикирования."),
		},
		split_screen = {
			label = w("Split screen", "Tela dividida", "分屏", "Écran partagé", "Pantalla dividida", "Разделённый экран"),
			info = w("Each player on one computer gets a view, a HUD and menus. Off, they share the top-down camera.", "Cada jogador no mesmo computador tem uma visão, um HUD e menus. Desligado, dividem a câmera vista de cima.", "同一台电脑上的每位玩家都有自己的画面、HUD 和菜单。关闭时共用俯视镜头。", "Chaque joueur sur le même ordinateur a une vue, un HUD et des menus. Désactivé, ils partagent la caméra du dessus.", "Cada jugador del mismo ordenador tiene una vista, un HUD y menús. Desactivado, comparten la cámara desde arriba.", "У каждого игрока за одним компьютером свой вид, HUD и меню. Если выключено, у всех общая камера сверху."),
		},
		split_two = {
			label = w("Layout for 2 players", "Disposição para 2 jogadores", "2 名玩家的布局", "Disposition pour 2 joueurs", "Disposición para 2 jugadores", "Расположение для 2 игроков"),
			info = w("How the screen splits for 2 players.", "Como a tela é dividida para 2 jogadores.", "2 名玩家时的分屏方式。", "Comment l'écran se partage pour 2 joueurs.", "Cómo se divide la pantalla para 2 jugadores.", "Как делится экран на 2 игроков."),
			choices = {
				side = w("Side by side", "Lado a lado", "左右并排", "Côte à côte", "Lado a lado", "Рядом"),
				stacked = w("Top and bottom", "Em cima e embaixo", "上下排列", "En haut et en bas", "Arriba y abajo", "Сверху и снизу"),
			},
		},
		split_three = {
			label = w("Layout for 3 players", "Disposição para 3 jogadores", "3 名玩家的布局", "Disposition pour 3 joueurs", "Disposición para 3 jugadores", "Расположение для 3 игроков"),
			info = w("How the screen splits for 3 players. The first player gets the large view.", "Como a tela é dividida para 3 jogadores. O primeiro jogador fica com a visão grande.", "3 名玩家时的分屏方式。第一位玩家使用大画面。", "Comment l'écran se partage pour 3 joueurs. Le premier joueur a la grande vue.", "Cómo se divide la pantalla para 3 jugadores. El primer jugador tiene la vista grande.", "Как делится экран на 3 игроков. Большой вид у первого игрока."),
			choices = {
				top = w("Large view on top", "Vista grande em cima", "大视图在上", "Grande vue en haut", "Vista grande arriba", "Большой вид сверху"),
				bottom = w("Large view at the bottom", "Vista grande embaixo", "大视图在下", "Grande vue en bas", "Vista grande abajo", "Большой вид снизу"),
			},
		},
		split_four = {
			label = w("Layout for 4 players", "Disposição para 4 jogadores", "4 名玩家的布局", "Disposition pour 4 joueurs", "Disposición para 4 jugadores", "Расположение для 4 игроков"),
			info = w("How the screen splits for 4 players.", "Como a tela é dividida para 4 jogadores.", "4 名玩家时的分屏方式。", "Comment l'écran se partage pour 4 joueurs.", "Cómo se divide la pantalla para 4 jugadores.", "Как делится экран на 4 игроков."),
			choices = {
				grid = w("2 x 2 grid", "Grade 2 x 2", "2 x 2 网格", "Grille 2 x 2", "Cuadrícula 2 x 2", "Сетка 2 x 2"),
				columns = w("4 columns", "4 colunas", "4 列", "4 colonnes", "4 columnas", "4 столбца"),
			},
		},
		split_gap = {
			label = w("Gap between views (px)", "Espaço entre as vistas (px)", "视图间距（像素）", "Écart entre les vues (px)", "Separación entre vistas (px)", "Промежуток между видами (пикс.)"),
			info = w("Pixels of black between the views. 0 leaves no gap.", "Pixels de preto entre as visões. 0 não deixa espaço.", "画面之间的黑色像素。0 表示没有间隔。", "Pixels de noir entre les vues. 0 ne laisse aucun espace.", "Píxeles de negro entre las vistas. 0 no deja espacio.", "Чёрные пиксели между видами. 0 убирает промежуток."),
		},
	},
}
