"""Writes src/words.lua, the words of the pause menu's rows by language: labels, groups and choices from
obsidian.json, and the short line under each row from INFO here.

    python tools/build_words.py

Run it after a change to a label in obsidian.json or to INFO. The game's Chinese font holds only the
characters the game uses, so check new Chinese words in the game (internal/testing/probes/rows.lua).
"""
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
LANGS = ["en", "pt-BR", "zh-CN", "fr", "es", "ru"]

INFO = {
    "camera_mode": ["The camera a mission starts with. The camera key switches in a mission.", "A câmera com que a missão começa. A tecla da câmera troca durante a missão.", "任务开始时使用的镜头。任务中可用镜头键切换。", "La caméra au début d'une mission. La touche de caméra en change pendant la mission.", "La cámara con la que empieza una misión. La tecla de cámara la cambia en la misión.", "Камера в начале миссии. Клавиша камеры переключает её во время миссии."],
    "look_speed": ["How fast the camera turns with the mouse or the right stick.", "A velocidade com que a câmera gira com o mouse ou o analógico direito.", "用鼠标或右摇杆转动镜头的速度。", "La vitesse à laquelle la caméra tourne avec la souris ou le stick droit.", "La velocidad con la que gira la cámara con el ratón o el stick derecho.", "Скорость поворота камеры мышью или правым стиком."],
    "invert_y": ["Moving the mouse up looks down.", "Mover o mouse para cima olha para baixo.", "鼠标向上移动时向下看。", "Déplacer la souris vers le haut regarde vers le bas.", "Mover el ratón hacia arriba mira hacia abajo.", "Движение мыши вверх опускает взгляд."],
    "shoulder": ["The side of the Helldiver the camera sits on.", "O lado do Helldiver em que a câmera fica.", "镜头位于 Helldiver 的哪一侧。", "Le côté du Helldiver où se place la caméra.", "El lado del Helldiver en el que se coloca la cámara.", "Сторона Helldiver, с которой стоит камера."],
    "foot_distance": ["Metres between the camera and the Helldiver on foot.", "Metros entre a câmera e o Helldiver a pé.", "步行时镜头与 Helldiver 之间的米数。", "Mètres entre la caméra et le Helldiver à pied.", "Metros entre la cámara y el Helldiver a pie.", "Метры между камерой и Helldiver, когда он пешком."],
    "side_distance": ["Metres between the camera and the shoulder, to the side.", "Metros entre a câmera e o ombro, para o lado.", "镜头与肩部之间的横向米数。", "Mètres entre la caméra et l'épaule, sur le côté.", "Metros entre la cámara y el hombro, hacia el lado.", "Метры между камерой и плечом в сторону."],
    "hide_stowed_support": ["The support weapon on the back is hidden while another weapon is in hand.", "A arma de suporte nas costas fica oculta enquanto outra arma está na mão.", "手持其他武器时，隐藏背上的支援武器。", "L'arme de soutien dans le dos est masquée quand une autre arme est en main.", "El arma de apoyo de la espalda se oculta mientras hay otra arma en la mano.", "Оружие поддержки за спиной скрыто, пока в руках другое оружие."],
    "scroll_distance": ["The mouse wheel moves the camera closer or farther instead of switching weapons.", "A roda do mouse aproxima ou afasta a câmera em vez de trocar de arma.", "鼠标滚轮用于拉近或拉远镜头，而不是切换武器。", "La molette rapproche ou éloigne la caméra au lieu de changer d'arme.", "La rueda del ratón acerca o aleja la cámara en vez de cambiar de arma.", "Колесо мыши приближает или отдаляет камеру вместо смены оружия."],
    "foot_fov": ["Vertical field of view on foot.", "Campo de visão vertical a pé.", "步行时的垂直视野。", "Champ de vision vertical à pied.", "Campo de visión vertical a pie.", "Вертикальный угол обзора пешком."],
    "camera_height": ["Raises or lowers the camera everywhere.", "Sobe ou desce a câmera em todos os casos.", "在所有情况下升高或降低镜头。", "Monte ou descend la caméra partout.", "Sube o baja la cámara en todos los casos.", "Поднимает или опускает камеру везде."],
    "ship_distance": ["Metres between the camera and the Helldiver on the Super Destroyer.", "Metros entre a câmera e o Helldiver no Super Destroyer.", "在 Super Destroyer 上镜头与 Helldiver 之间的米数。", "Mètres entre la caméra et le Helldiver sur le Super Destroyer.", "Metros entre la cámara y el Helldiver en el Super Destroyer.", "Метры между камерой и Helldiver на Super Destroyer."],
    "hellpod_camera": ["The camera rides down above the Hellpod when the Helldiver drops in.", "A câmera desce acima do Hellpod quando o Helldiver é lançado.", "Helldiver 空降时，镜头跟在 Hellpod 上方下降。", "La caméra descend au-dessus du Hellpod quand le Helldiver est largué.", "La cámara baja sobre el Hellpod cuando el Helldiver es lanzado.", "Камера спускается над Hellpod при высадке Helldiver."],
    "dive_camera": ["The camera comes down during a dive.", "A câmera desce durante um mergulho.", "飞扑时镜头降低。", "La caméra descend pendant un plongeon.", "La cámara baja durante una zambullida.", "Камера опускается во время прыжка."],
    "downed_camera": ["The camera sits low and farther back while the Helldiver is down.", "A câmera fica baixa e mais afastada enquanto o Helldiver está caído.", "Helldiver 倒地时，镜头更低更远。", "La caméra est basse et plus en retrait quand le Helldiver est à terre.", "La cámara queda baja y más atrás mientras el Helldiver está derribado.", "Камера стоит низко и дальше, пока Helldiver сбит с ног."],
    "death_cam": ["After a death the camera stays on the body, then follows an ally.", "Após a morte, a câmera fica no corpo e depois segue um aliado.", "死亡后镜头先停在身体上，然后跟随队友。", "Après la mort, la caméra reste sur le corps, puis suit un allié.", "Tras una muerte, la cámara se queda en el cuerpo y luego sigue a un aliado.", "После смерти камера остаётся на теле, затем следует за союзником."],
    "extraction_camera": ["The camera rides the shuttle out after extraction.", "A câmera acompanha a nave na saída após a extração.", "撤离后镜头跟随飞船离开。", "La caméra accompagne la navette après l'extraction.", "La cámara acompaña a la lanzadera tras la extracción.", "После эвакуации камера улетает вместе с шаттлом."],
    "camera_shake": ["How much explosions, impacts and the Hellpod landing shake the camera.", "Quanto explosões, impactos e o pouso do Hellpod tremem a câmera.", "爆炸、撞击和 Hellpod 着陆使镜头震动的程度。", "À quel point les explosions, les impacts et l'atterrissage du Hellpod secouent la caméra.", "Cuánto sacuden la cámara las explosiones, los impactos y el aterrizaje del Hellpod.", "Насколько взрывы, удары и посадка Hellpod трясут камеру."],
    "explosion_kick": ["Explosions nearby knock the camera. Follows the shake strength.", "Explosões próximas empurram a câmera. Segue a força do tremor.", "附近的爆炸会冲击镜头。强度随镜头震动设置。", "Les explosions proches bousculent la caméra. Suit la force des secousses.", "Las explosiones cercanas golpean la cámara. Sigue la fuerza de la sacudida.", "Взрывы рядом толкают камеру. Зависит от силы тряски."],
    "vehicle_distance": ["Metres between the camera and the vehicle.", "Metros entre a câmera e o veículo.", "镜头与载具之间的米数。", "Mètres entre la caméra et le véhicule.", "Metros entre la cámara y el vehículo.", "Метры между камерой и техникой."],
    "vehicle_fov": ["Vertical field of view in a vehicle.", "Campo de visão vertical em um veículo.", "载具中的垂直视野。", "Champ de vision vertical dans un véhicule.", "Campo de visión vertical en un vehículo.", "Вертикальный угол обзора в технике."],
    "throw_arc": ["A dashed line shows where a held grenade or stratagem ball, or an aimed Rumbler or Obliterator shell, would fly.", "Uma linha tracejada mostra por onde voaria a granada ou esfera de estratagema na mão, ou o projétil do Rumbler ou Obliterator na mira.", "虚线显示手中的手雷或战略配备信标，以及瞄准中的 Rumbler 或 Obliterator 炮弹的飞行路线。", "Une ligne pointillée montre la trajectoire de la grenade ou balise de stratagème en main, ou d'un obus de Rumbler ou d'Obliterator visé.", "Una línea discontinua muestra por dónde volaría la granada o esfera de estratagema en la mano, o el proyectil apuntado del Rumbler u Obliterator.", "Пунктир показывает путь гранаты или маяка стратагемы в руке, а также снаряда Rumbler или Obliterator при прицеливании."],
    "weapon_ergonomics": ["Shots leave along the weapon, which swings onto the crosshair. Off, shots go straight to the crosshair.", "Os tiros saem na direção da arma, que gira até a mira. Desligado, vão direto para a mira.", "子弹沿武器方向射出，武器会转向准星。关闭时子弹直接飞向准星。", "Les tirs partent dans l'axe de l'arme, qui rejoint le réticule. Désactivé, ils vont droit au réticule.", "Los disparos salen en la dirección del arma, que gira hacia la mira. Desactivado, van directos a la mira.", "Выстрелы идут вдоль оружия, которое поворачивается к прицелу. Если выключено, они летят прямо в прицел."],
    "aim_pose": ["The Helldiver bends up or down so the weapon points at the crosshair.", "O Helldiver se inclina para cima ou para baixo para apontar a arma para a mira.", "Helldiver 会上下弯身，使武器指向准星。", "Le Helldiver se penche vers le haut ou le bas pour pointer l'arme vers le réticule.", "El Helldiver se inclina hacia arriba o abajo para que el arma apunte a la mira.", "Helldiver наклоняется вверх или вниз, чтобы оружие смотрело на прицел."],
    "ammo_bar": ["A short arc by the crosshair shows the magazine, laser heat or arc charge.", "Um arco curto perto da mira mostra o carregador, o calor do laser ou a carga do arco.", "准星旁的短弧线显示弹匣、激光热量或电弧充能。", "Un petit arc près du réticule montre le chargeur, la chaleur du laser ou la charge de l'arc.", "Un arco corto junto a la mira muestra el cargador, el calor del láser o la carga del arco.", "Короткая дуга у прицела показывает магазин, нагрев лазера или заряд дуги."],
    "ammo_bar_position": ["Where the ammo bar sits around the crosshair.", "Onde a barra de munição fica ao redor da mira.", "弹药条在准星周围的位置。", "L'endroit de la barre de munitions autour du réticule.", "Dónde se sitúa la barra de munición alrededor de la mira.", "Где вокруг прицела стоит полоса боеприпасов."],
    "ammo_bar_curved": ["On, the bar curves around the crosshair. Off, it is straight.", "Ligado, a barra se curva ao redor da mira. Desligado, é reta.", "开启时弹药条围绕准星弯曲，关闭时为直线。", "Activé, la barre se courbe autour du réticule. Désactivé, elle est droite.", "Activado, la barra se curva alrededor de la mira. Desactivado, es recta.", "Если включено, полоса огибает прицел. Если выключено, она прямая."],
    "ammo_bar_scale": ["The size of the ammo bar and how far it sits from the crosshair.", "O tamanho da barra de munição e a distância dela até a mira.", "弹药条的大小及其与准星的距离。", "La taille de la barre de munitions et sa distance au réticule.", "El tamaño de la barra de munición y su distancia a la mira.", "Размер полосы боеприпасов и расстояние до прицела."],
    "ammo_bar_length": ["How long the ammo bar is, times the default length.", "O comprimento da barra de munição, em vezes o padrão.", "弹药条的长度，为默认长度的倍数。", "La longueur de la barre de munitions, en multiple de la longueur par défaut.", "El largo de la barra de munición, en veces el largo predeterminado.", "Длина полосы боеприпасов относительно обычной."],
    "compass": ["A compass at the top of the screen with objectives and map markers.", "Uma bússola no topo da tela com objetivos e marcadores do mapa.", "屏幕上方的指南针，显示目标和地图标记。", "Une boussole en haut de l'écran avec les objectifs et les marqueurs de la carte.", "Una brújula en la parte superior de la pantalla con objetivos y marcas del mapa.", "Компас вверху экрана с целями и метками карты."],
    "compass_width": ["How wide the compass is.", "A largura da bússola.", "指南针的长度。", "La largeur de la boussole.", "El ancho de la brújula.", "Ширина компаса."],
    "compass_opacity": ["How solid the panel behind the compass is.", "O quanto o painel atrás da bússola é opaco.", "指南针背后面板的不透明度。", "L'opacité du panneau derrière la boussole.", "Lo opaco que es el panel detrás de la brújula.", "Насколько плотная панель за компасом."],
    "compass_angle": ["The middle line of the compass and the heading in degrees.", "A linha do meio da bússola e a direção em graus.", "指南针中间的线和以度为单位的朝向。", "La ligne au centre de la boussole et le cap en degrés.", "La línea central de la brújula y el rumbo en grados.", "Средняя линия компаса и курс в градусах."],
    "pings": ["The ping key marks what the crosshair is on for the squad.", "A tecla de marcação marca para o esquadrão o que está na mira.", "标记键为小队标记准星所指之处。", "La touche de marquage montre à l'escouade ce qui est sous le réticule.", "La tecla de marcar señala al escuadrón lo que está en la mira.", "Клавиша метки отмечает для отряда то, на что наведён прицел."],
    "ping_pad": ["Held for a moment, it pings. On the d-pad it takes the place of the callout of that direction.", "Segurado por um momento, marca. No direcional, ocupa o lugar da fala daquela direção.", "按住片刻即可标记。使用方向键时，会取代该方向的语音。", "Maintenu un instant, il marque. Sur la croix, il remplace la réplique de cette direction.", "Mantenido un momento, marca. En la cruceta, ocupa el lugar de la frase de esa dirección.", "При коротком удержании ставит метку. На крестовине заменяет реплику этого направления."],
    "radar": ["A ring around the crosshair shows enemies close by on the sides and behind.", "Um anel ao redor da mira mostra inimigos próximos dos lados e atrás.", "准星周围的圆环显示两侧和身后附近的敌人。", "Un anneau autour du réticule montre les ennemis proches sur les côtés et derrière.", "Un anillo alrededor de la mira muestra los enemigos cercanos a los lados y detrás.", "Кольцо вокруг прицела показывает врагов рядом по бокам и сзади."],
    "radar_range": ["How close an enemy must be to show on the ring.", "A que distância um inimigo precisa estar para aparecer no anel.", "敌人多近时会显示在圆环上。", "La distance à laquelle un ennemi apparaît sur l'anneau.", "Lo cerca que debe estar un enemigo para aparecer en el anillo.", "Насколько близко должен быть враг, чтобы появиться на кольце."],
    "edge_markers": ["Stratagem beacons out of view show at the edge of the screen.", "Sinalizadores de estratagema fora de vista aparecem na borda da tela.", "视野外的战略配备信标显示在屏幕边缘。", "Les balises de stratagème hors de vue apparaissent au bord de l'écran.", "Las balizas de estratagema fuera de la vista aparecen en el borde de la pantalla.", "Маяки стратагем вне поля зрения видны у края экрана."],
    "beacon_icon": ["The crosshair on a beacon's beam shows the stratagem's icon there.", "A mira no feixe de um sinalizador mostra ali o ícone do estratagema.", "准星对准信标光束时，会在那里显示战略配备图标。", "Le réticule sur le faisceau d'une balise y montre l'icône du stratagème.", "La mira sobre el haz de una baliza muestra allí el icono de la estratagema.", "Прицел на луче маяка показывает там значок стратагемы."],
    "names_above": ["Name cards of players show above their heads.", "Os cartões com o nome dos jogadores aparecem acima da cabeça deles.", "玩家的名牌显示在头顶上方。", "Les noms des joueurs s'affichent au-dessus de leur tête.", "Las tarjetas con el nombre de los jugadores aparecen sobre su cabeza.", "Имена игроков видны над их головами."],
    "hud_on_map": ["The mod's HUD stays on screen while the map is open.", "O HUD do mod continua na tela enquanto o mapa está aberto.", "打开地图时，本模组的 HUD 保留在屏幕上。", "Le HUD du mod reste à l'écran quand la carte est ouverte.", "El HUD del mod sigue en pantalla mientras el mapa está abierto.", "HUD мода остаётся на экране, пока открыта карта."],
    "hit_indicators": ["A bar near the crosshair points to where a hit came from.", "Uma barra perto da mira aponta de onde veio o golpe.", "准星附近的短条指向伤害来源。", "Une barre près du réticule indique d'où vient un coup.", "Una barra cerca de la mira señala de dónde vino un golpe.", "Полоска у прицела показывает, откуда пришёл удар."],
    "hurt_feedback": ["The screen edges flash red and the camera shakes on a hit.", "As bordas da tela piscam em vermelho e a câmera treme ao levar dano.", "受到伤害时屏幕边缘闪红，镜头震动。", "Les bords de l'écran clignotent en rouge et la caméra tremble à chaque coup.", "Los bordes de la pantalla parpadean en rojo y la cámara tiembla al recibir un golpe.", "При ударе края экрана вспыхивают красным и камера трясётся."],
    "alarm_effect": ["An alarm pulses the screen edges red instead of the game's overlay.", "Um alarme pulsa as bordas da tela em vermelho em vez do efeito do jogo.", "警报时屏幕边缘闪现红色，取代游戏原有的效果。", "Une alarme fait pulser les bords de l'écran en rouge au lieu de l'effet du jeu.", "Una alarma hace parpadear en rojo los bordes de la pantalla en lugar del efecto del juego.", "При тревоге края экрана пульсируют красным вместо эффекта игры."],
    "reduce_fog": ["How fast the fog builds up with distance. 1 is the game's fog, 0 no fog.", "A rapidez com que a névoa aumenta com a distância. 1 é a névoa do jogo, 0 é sem névoa.", "雾随距离变浓的速度。1 为游戏原有的雾，0 为无雾。", "La vitesse à laquelle le brouillard s'épaissit avec la distance. 1 : celui du jeu, 0 : aucun.", "La rapidez con la que la niebla aumenta con la distancia. 1 es la del juego, 0 sin niebla.", "Как быстро туман сгущается с расстоянием. 1: туман игры, 0: без тумана."],
    "depth_of_field": ["Which part of the picture stays sharp.", "Qual parte da imagem fica nítida.", "画面的哪一部分保持清晰。", "La partie de l'image qui reste nette.", "Qué parte de la imagen queda nítida.", "Какая часть изображения остаётся резкой."],
    "far_view": ["The view and the detail of distant models reach farther.", "A visão e o detalhe dos modelos distantes vão mais longe.", "视野和远处模型的细节距离更远。", "La vue et le détail des modèles lointains portent plus loin.", "La vista y el detalle de los modelos lejanos llegan más lejos.", "Обзор и детали дальних моделей видны дальше."],
    "sky_ship": ["The Super Destroyer hangs in the sky during a mission.", "O Super Destroyer fica no céu durante a missão.", "任务期间 Super Destroyer 停在空中。", "Le Super Destroyer reste dans le ciel pendant une mission.", "El Super Destroyer permanece en el cielo durante la misión.", "Super Destroyer висит в небе во время миссии."],
    "eagle_flybys": ["Eagle-1 flies over airstrikes, napalm strikes, strafing runs and dive bombs.", "A Eagle-1 sobrevoa ataques aéreos, de napalm, rasantes e bombas de mergulho.", "Eagle-1 会飞过空袭、凝固汽油弹、扫射和俯冲轰炸的地点。", "Eagle-1 survole les frappes aériennes, au napalm, les mitraillages et les bombes en piqué.", "Eagle-1 sobrevuela los ataques aéreos, de napalm, las ráfagas y las bombas en picado.", "Eagle-1 пролетает над авиаударами, напалмом, обстрелами и бомбами с пикирования."],
    "split_screen": ["Each player on one computer gets a view, a HUD and menus. Off, they share the top-down camera.", "Cada jogador no mesmo computador tem uma visão, um HUD e menus. Desligado, dividem a câmera vista de cima.", "同一台电脑上的每位玩家都有自己的画面、HUD 和菜单。关闭时共用俯视镜头。", "Chaque joueur sur le même ordinateur a une vue, un HUD et des menus. Désactivé, ils partagent la caméra du dessus.", "Cada jugador del mismo ordenador tiene una vista, un HUD y menús. Desactivado, comparten la cámara desde arriba.", "У каждого игрока за одним компьютером свой вид, HUD и меню. Если выключено, у всех общая камера сверху."],
    "split_two": ["How the screen splits for 2 players.", "Como a tela é dividida para 2 jogadores.", "2 名玩家时的分屏方式。", "Comment l'écran se partage pour 2 joueurs.", "Cómo se divide la pantalla para 2 jugadores.", "Как делится экран на 2 игроков."],
    "split_three": ["How the screen splits for 3 players. The first player gets the large view.", "Como a tela é dividida para 3 jogadores. O primeiro jogador fica com a visão grande.", "3 名玩家时的分屏方式。第一位玩家使用大画面。", "Comment l'écran se partage pour 3 joueurs. Le premier joueur a la grande vue.", "Cómo se divide la pantalla para 3 jugadores. El primer jugador tiene la vista grande.", "Как делится экран на 3 игроков. Большой вид у первого игрока."],
    "split_four": ["How the screen splits for 4 players.", "Como a tela é dividida para 4 jogadores.", "4 名玩家时的分屏方式。", "Comment l'écran se partage pour 4 joueurs.", "Cómo se divide la pantalla para 4 jugadores.", "Как делится экран на 4 игроков."],
    "split_gap": ["Pixels of black between the views. 0 leaves no gap.", "Pixels de preto entre as visões. 0 não deixa espaço.", "画面之间的黑色像素。0 表示没有间隔。", "Pixels de noir entre les vues. 0 ne laisse aucun espace.", "Píxeles de negro entre las vistas. 0 no deja espacio.", "Чёрные пиксели между видами. 0 убирает промежуток."],
}


def lua(words):
    text = [json.dumps(words[k], ensure_ascii=False) for k in LANGS]
    return "w(" + ", ".join(text) + ")"


def main():
    manifest = json.loads((ROOT / "obsidian.json").read_text(encoding="utf-8"))
    out = [
        "-- Written by tools/build_words.py: the words of the pause menu's rows, by language. Labels, groups and",
        "-- choices come from obsidian.json, the infos from the tool.",
        "local function w(en, pt, zh, fr, es, ru)",
        '\t-- The game calls Simplified Chinese "chs", and Obsidian API looks words up by that name.',
        '\treturn { en = en, ["pt-BR"] = pt, ["zh-CN"] = zh, chs = zh, fr = fr, es = es, ru = ru }',
        "end",
        "return {",
        "\tgroups = {",
    ]
    for g in manifest["option_groups"]:
        out.append(f"\t\t{g['id']} = {lua(g['label'])},")
    out.append("\t},\n\trows = {")
    for o in manifest["options"]:
        if o["id"] not in INFO:
            continue
        out.append(f"\t\t{o['id']} = {{")
        out.append(f"\t\t\tlabel = {lua(o['label'])},")
        out.append(f"\t\t\tinfo = {lua(dict(zip(LANGS, INFO[o['id']], strict=True)))},")
        if o.get("choices"):
            out.append("\t\t\tchoices = {")
            for c in o["choices"]:
                out.append(f"\t\t\t\t{c['id']} = {lua(c['label'])},")
            out.append("\t\t\t},")
        out.append("\t\t},")
    out.append("\t},\n}\n")
    (ROOT / "src/words.lua").write_text("\n".join(out), encoding="utf-8", newline="\n")


if __name__ == "__main__":
    main()
