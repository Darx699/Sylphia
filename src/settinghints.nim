## Stable option IDs are shared with the modifier controls and search results.
proc settingHint(id: int): string =
  case id
  of 0: settingsText(
    "Adjust song volume during play.",
    "Règle le volume du morceau en jeu.",
    "Ajusta el volumen de la canción al jugar.")
  of 1: settingsText(
    "Set the volume of hit and miss sounds.",
    "Règle le volume des sons de réussite et d’erreur.",
    "Ajusta el volumen de los aciertos y fallos.")
  of 2: settingsText(
    "Positive values play the music earlier relative to the notes.",
    "Une valeur positive avance la musique par rapport aux notes.",
    "Un valor positivo adelanta la música respecto a las notas.")
  of 3: settingsText(
    "Raise this to move farther with each mouse motion in relative mode.",
    "En mode relatif, augmente cette valeur pour aller plus loin à chaque geste.",
    "En modo relativo, aumenta el valor para recorrer más distancia con cada gesto.")
  of 4: settingsText(
    "Relative uses mouse movement. Absolute follows the pointer position.",
    "Le mode relatif suit les déplacements, le mode absolu suit la position.",
    "El modo relativo usa el movimiento del ratón y el absoluto usa su posición.")
  of 5: settingsText(
    "Press F11 to switch between fullscreen and windowed play.",
    "Appuie sur F11 pour passer du plein écran à la fenêtre et inversement.",
    "Pulsa F11 para alternar entre pantalla completa y ventana.")
  of 6: settingsText(
    "Hold the camera still and disable spins, trails and hit effects.",
    "Fixe la caméra et désactive les rotations, la traînée et les effets d’impact.",
    "Fija la cámara y desactiva los giros, la estela y los efectos de impacto.")
  of 7: settingsText(
    "Restart solo attempts automatically when you run out of energy.",
    "Relance automatiquement la partie solo quand ton énergie tombe à zéro.",
    "Reinicia la partida en solitario al agotar la energía.")
  of 8: settingsText(
    "Change the playback speed of both music and notes.",
    "Modifie la vitesse de la musique et des notes.",
    "Cambia la velocidad de la música y las notas.")
  of 9: settingsText(
    "Set how long a note stays hittable after its beat, in milliseconds.",
    "Définit combien de millisecondes après le temps tu peux encore toucher la note.",
    "Elige cuántos milisegundos después del pulso puedes acertar la nota.")
  of 10: settingsText(
    "Widen the square hit area to allow less precise aiming.",
    "Élargis la zone carrée de détection pour viser plus facilement.",
    "Amplía la zona cuadrada de acierto para apuntar con más margen.")
  of 11: settingsText(
    "Keep the same real-time hit window when you change song speed.",
    "Conserve la même durée réelle de frappe quand la vitesse change.",
    "Mantén el mismo tiempo real de acierto al cambiar la velocidad.")
  of 12: settingsText(
    "Spread notes 35% farther from the centre and shorten the hit window by 20%.",
    "Éloigne les notes du centre de 35 % et réduit la fenêtre de frappe de 20 %.",
    "Aleja las notas un 35 % del centro y reduce la ventana de acierto un 20 %.")
  of 13: settingsText(
    "Swap the left and right sides of the chart.",
    "Inverse la gauche et la droite de la carte.",
    "Intercambia la izquierda y la derecha del mapa.")
  of 14: settingsText(
    "Swap the top and bottom of the chart.",
    "Inverse le haut et le bas de la carte.",
    "Intercambia la parte superior e inferior del mapa.")
  of 15: settingsText(
    "Classic restores half an energy point per hit. Legacy restores one.",
    "Le mode classique rend un demi-point d’énergie par note réussie, l’ancien en rend un.",
    "El modo clásico recupera medio punto de energía por acierto y el antiguo recupera uno.")
  of 16: settingsText(
    "Keep playing at zero energy. Misses still break your combo.",
    "Continue à jouer sans énergie. Une erreur brise toujours le combo.",
    "Sigue jugando sin energía. Los fallos aún rompen el combo.")
  of 17: settingsText(
    "Raise maximum energy from 5 to 8, or from 6 to 10 in Legacy.",
    "Porte l’énergie maximale de 5 à 8, ou de 6 à 10 en mode ancien.",
    "Sube la energía máxima de 5 a 8, o de 6 a 10 en el modo antiguo.")
  of 18: settingsText(
    "Lose one energy point per miss with no recovery on hits.",
    "Chaque erreur coûte un point d’énergie et les réussites ne restaurent rien.",
    "Cada fallo cuesta un punto de energía y los aciertos no recuperan nada.")
  of 19: settingsText(
    "End the run on the first miss.",
    "Termine la partie dès la première erreur.",
    "Termina la partida al primer fallo.")
  of 20: settingsText(
    "Prevent pausing during solo play.",
    "Empêche la mise en pause en solo.",
    "Impide pausar la partida en solitario.")
  of 21: settingsText(
    "Resize notes without changing the hit area.",
    "Modifie la taille des notes sans changer la zone de détection.",
    "Cambia el tamaño de las notas sin alterar la zona de acierto.")
  of 22: settingsText(
    "Resize the cursor and its trail without changing aim sensitivity.",
    "Redimensionne le curseur et sa traînée sans changer la sensibilité.",
    "Ajusta el tamaño del cursor y la estela sin cambiar la sensibilidad.")
  of 23: settingsText(
    "Higher values bring notes in faster and leave less time to read them.",
    "Une valeur élevée accélère l’approche et laisse moins de temps pour lire les notes.",
    "Un valor mayor acelera la llegada de las notas y deja menos tiempo para leerlas.")
  of 24: settingsText(
    "Choose a background or drop an image here. Void gives a black field.",
    "Choisis un fond ou dépose une image ici. Le mode Vide donne un fond noir.",
    "Elige un fondo o suelta aquí una imagen. El modo Vacío da un fondo negro.")
  of 25: settingsText(
    "Click to edit colours or drop a Rhythia or SS+ colour set into the picker.",
    "Clique pour modifier la palette ou dépose un fichier de couleurs Rhythia ou SS+ dans le sélecteur.",
    "Haz clic para editar la paleta o suelta un archivo de colores de Rhythia o SS+ en el selector.")
  of 26: settingsText(
    "Draw a 3 × 3 grid to help line up your aim.",
    "Affiche une grille de 3 × 3 pour t’aider à viser.",
    "Muestra una cuadrícula de 3 × 3 para ayudarte a apuntar.")
  of 27: settingsText(
    "Draw a fading path behind the cursor. Requires motion effects.",
    "Trace le trajet du curseur si les animations sont activées.",
    "Dibuja el recorrido del cursor si los efectos de movimiento están activos.")
  of 28: settingsText(
    "Outline up to three notes due in the next 220 ms.",
    "Trace le contour de trois notes au maximum dans les 220 ms à venir.",
    "Dibuja el contorno de hasta tres notas que llegarán en los próximos 220 ms.")
  of 29: settingsText(
    "Set camera movement strength for Half Lock and Reverse Lock.",
    "Règle les mouvements de caméra en mode Semi-verrouillé ou Verrou inversé.",
    "Ajusta el movimiento de la cámara con bloqueo parcial o inverso.")
  of 30: settingsText(
    "Choose between square and rounded note shapes.",
    "Choisis des notes carrées ou arrondies.",
    "Elige entre notas cuadradas o redondeadas.")
  of 31: settingsText(
    "Outline the play area even when the grid is hidden.",
    "Délimite la zone de jeu même si la grille est masquée.",
    "Enmarca la zona de juego aunque la cuadrícula esté oculta.")
  of 32: settingsText(
    "Match frame presentation to your display to reduce tearing.",
    "Synchronise les images avec l’écran pour réduire les déchirures.",
    "Sincroniza los fotogramas con la pantalla para evitar cortes de imagen.")
  of 33: settingsText(
    "Cap the frame rate to reduce GPU load, or choose Uncapped.",
    "Limite les images par seconde pour soulager la carte graphique ou désactive la limite.",
    "Limita los fotogramas por segundo para reducir la carga gráfica o quita el límite.")
  of 34: settingsText(
    "Lower the 3D resolution for speed or raise it for sharper notes.",
    "Baisse la résolution 3D pour gagner en fluidité ou augmente-la pour des notes plus nettes.",
    "Baja la resolución 3D para ganar fluidez o súbela para ver notas más nítidas.")
  of 35: settingsText(
    "Use borderless fullscreen for easier switching between apps.",
    "Utilise le plein écran sans bordure pour changer d’application plus facilement.",
    "Usa la pantalla completa sin bordes para cambiar de aplicación con facilidad.")
  of 36: settingsText(
    "A wider field of view makes the play area appear smaller.",
    "Un champ de vision plus large réduit la taille apparente du terrain.",
    "Un campo de visión mayor hace que la zona de juego parezca más pequeña.")
  of 37: settingsText(
    "Keep the camera fixed or let it move with or against the cursor.",
    "Fixe la caméra ou fais-la suivre le curseur dans un sens ou dans l’autre.",
    "Fija la cámara o haz que se mueva a favor o en contra del cursor.")
  of 38: settingsText(
    "Let the camera follow the cursor beyond its usual movement limit.",
    "Permets à la caméra de suivre le curseur au-delà de sa limite habituelle.",
    "Permite que la cámara siga al cursor más allá de su límite habitual.")
  of 39: settingsText(
    "Skip the two-second lead-in before solo play.",
    "Supprime les deux secondes d’attente avant une partie solo.",
    "Omite los dos segundos de espera antes de jugar en solitario.")
  of 40: settingsText(
    "Adjust all audio together. Choose your output device below.",
    "Règle le volume général. Choisis la sortie audio ci-dessous.",
    "Ajusta todo el sonido a la vez. Elige la salida de audio abajo.")
  of 41: settingsText(
    "Set the volume of song previews in the library.",
    "Règle le volume des extraits de la bibliothèque.",
    "Ajusta el volumen de las muestras en la biblioteca.")
  of 42: settingsText(
    "Play a sound when you hit a note.",
    "Joue un son quand tu touches une note.",
    "Reproduce un sonido al acertar una nota.")
  of 43: settingsText(
    "Play a sound when you miss a note.",
    "Joue un son quand tu rates une note.",
    "Reproduce un sonido al fallar una nota.")
  of 44: settingsText(
    "Play the full song from the beginning when you select it.",
    "Joue le morceau en entier depuis le début dès que tu le sélectionnes.",
    "Reproduce la canción completa desde el principio al seleccionarla.")
  of 45: settingsText(
    "Allow cover searches by artist and song, downloads, duels and optional Discord activity.",
    "Autorise la recherche de pochettes par titre et artiste, les téléchargements, les duels et Discord.",
    "Permite buscar portadas por artista y canción, descargar mapas, jugar duelos y usar Discord.")
  of 46: settingsText(
    "Enter mm:ss or seconds, or use ±5 s. Practice saves no records or replays.",
    "Saisis mm:ss ou des secondes, ou utilise ±5 s. Aucun record ni replay en entraînement.",
    "Escribe mm:ss o segundos, o usa ±5 s. La práctica no guarda récords ni repeticiones.")
  of 47: settingsText(
    "Capture the mouse in relative mode to keep movement going at screen edges.",
    "Capture la souris en mode relatif pour continuer à bouger au bord de l’écran.",
    "Captura el ratón en modo relativo para seguir moviéndote en los bordes.")
  of 48: settingsText(
    "Increase the distance to see upcoming notes earlier.",
    "Augmente la distance pour voir arriver les notes plus tôt.",
    "Aumenta la distancia para ver antes las próximas notas.")
  of 49: settingsText(
    "Set how much of the approach notes take to reach full brightness.",
    "Règle la part du trajet nécessaire pour atteindre la luminosité maximale.",
    "Ajusta la parte del recorrido que tardan las notas en alcanzar su brillo máximo.")
  of 50: settingsText(
    "Lower this to make notes more transparent. Zero hides them.",
    "Réduis cette valeur pour rendre les notes translucides. Zéro les masque.",
    "Reduce este valor para hacer las notas más transparentes. Cero las oculta.")
  of 51: settingsText(
    "Tilt notes vertically as they approach. Negative values reverse the spin.",
    "Fais basculer les notes de haut en bas. Une valeur négative inverse le sens.",
    "Inclina las notas de arriba abajo. Un valor negativo invierte el giro.")
  of 52: settingsText(
    "Turn notes from side to side. Negative values reverse the spin.",
    "Fais pivoter les notes de gauche à droite. Une valeur négative inverse le sens.",
    "Gira las notas de lado a lado. Un valor negativo invierte el giro.")
  of 53: settingsText(
    "Rotate notes in the plane of the screen, in degrees per second.",
    "Fais tourner les notes dans le plan de l’écran, en degrés par seconde.",
    "Gira las notas en el plano de la pantalla, en grados por segundo.")
  of 54: settingsText(
    "Let unhit notes travel past the hit plane before disappearing.",
    "Laisse les notes dépasser le plan de frappe avant de disparaître.",
    "Deja que las notas pasen del plano de acierto antes de desaparecer.")
  of 55: settingsText(
    "Grow notes to full size as they appear.",
    "Fais grandir les notes à leur apparition.",
    "Haz que las notas crezcan al aparecer.")
  of 56: settingsText(
    "Fade approaching notes near the beat. Adjust the fade with Half ghost strength.",
    "Estompe les notes juste avant le temps. Règle l’intensité du semi-fantôme.",
    "Atenúa las notas al acercarse el pulso. Ajusta la intensidad del semifantasma.")
  of 57: settingsText(
    "Attach guide outlines to moving notes as they approach.",
    "Fais suivre les notes par leurs contours pendant l’approche.",
    "Haz que los contornos sigan a las notas mientras se acercan.")
  of 58: settingsText(
    "Show a brief flash for each successful hit.",
    "Affiche un bref éclat à chaque note réussie.",
    "Muestra un destello breve en cada acierto.")
  of 59: settingsText(
    "Mark the position of each missed note with a brief flash.",
    "Marque l’emplacement de chaque note ratée par un bref éclat.",
    "Marca la posición de cada nota fallada con un destello.")
  of 60: settingsText(
    "Centre the hit effect on your cursor instead of the note.",
    "Centre l’effet de réussite sur le curseur plutôt que sur la note.",
    "Centra el efecto de acierto en el cursor en vez de en la nota.")
  of 61: settingsText(
    "Shift the grid and border as you move. Zero disables the shift.",
    "Décale la grille et le cadre selon tes gestes. Zéro désactive le décalage.",
    "Desplaza la cuadrícula y el borde al moverte. Cero desactiva el efecto.")
  of 62: settingsText(
    "Shift the side panels as you aim. Zero disables the shift.",
    "Décale les panneaux latéraux quand tu vises. Zéro désactive le décalage.",
    "Mueve los paneles laterales al apuntar. Cero desactiva el efecto.")
  of 63: settingsText(
    "Increase camera movement near the edges of the play area.",
    "Accentue le mouvement de caméra près des bords du terrain.",
    "Aumenta el movimiento de la cámara cerca de los bordes de la zona de juego.")
  of 64: settingsText(
    "Narrow the trail towards its tail.",
    "Affine la traînée vers son extrémité.",
    "Estrecha la estela hacia el extremo.")
  of 65: settingsText(
    "Make older parts of the trail more transparent.",
    "Rends les parties les plus anciennes de la traînée plus transparentes.",
    "Haz más transparentes las partes más antiguas de la estela.")
  of 66: settingsText(
    "Set how many milliseconds the trail lasts after each movement.",
    "Règle la durée de la traînée après chaque geste, en millisecondes.",
    "Ajusta los milisegundos que dura la estela después de cada movimiento.")
  of 67: settingsText(
    "Increase the number of points used to smooth trail curves.",
    "Augmente le nombre de points qui adoucissent les courbes de la traînée.",
    "Aumenta los puntos que suavizan las curvas de la estela.")
  of 68: settingsText(
    "Trim long strokes so the trail covers fewer notes during fast movements.",
    "Raccourcis les longs tracés pour masquer moins de notes lors des gestes rapides.",
    "Recorta los trazos largos para tapar menos notas en movimientos rápidos.")
  of 69: settingsText(
    "Show the in-game cursor. Hiding it also hides the trail.",
    "Affiche le curseur en jeu. Le masquer cache aussi la traînée.",
    "Muestra el cursor en el juego. Al ocultarlo también se oculta la estela.")
  of 70: settingsText(
    "Rotate the dot inside the cursor in degrees per second.",
    "Fais tourner le point du curseur en degrés par seconde.",
    "Gira el punto del cursor en grados por segundo.")
  of 71: settingsText(
    "Point the cursor’s inner dot in the direction of travel.",
    "Oriente le point du curseur dans le sens du mouvement.",
    "Orienta el punto del cursor en la dirección del movimiento.")
  of 72: settingsText(
    "Show consecutive hits as the main counter. Turn off to show the multiplier.",
    "Affiche les réussites consécutives. Désactive pour voir le multiplicateur.",
    "Muestra los aciertos seguidos. Desactiva para ver el multiplicador.")
  of 73: settingsText(
    "Show remaining energy along the bottom of the screen.",
    "Affiche l’énergie restante en bas de l’écran.",
    "Muestra la energía restante en la parte inferior de la pantalla.")
  of 74: settingsText(
    "Show elapsed time, song length and progress in the left panel.",
    "Affiche le temps écoulé, la durée et la progression à gauche.",
    "Muestra el tiempo transcurrido, la duración y el progreso a la izquierda.")
  of 75: settingsText(
    "Show the song title and timing details on the left.",
    "Affiche le titre et les indications de temps à gauche.",
    "Muestra el título y los tiempos de la canción a la izquierda.")
  of 76: settingsText(
    "Show your score and performance details on the right.",
    "Affiche ton score et tes statistiques à droite.",
    "Muestra tu puntuación y estadísticas a la derecha.")
  of 77: settingsText(
    "Show the percentage of notes hit so far under your score.",
    "Affiche le pourcentage de notes réussies sous ton score.",
    "Muestra el porcentaje de aciertos hasta ahora bajo la puntuación.")
  of 78: settingsText(
    "Show the current letter grade under your score.",
    "Affiche ta note actuelle sous forme de lettre sous le score.",
    "Muestra la calificación actual en letras bajo la puntuación.")
  of 79: settingsText(
    "Include playback speed in the left panel.",
    "Ajoute la vitesse de lecture au panneau de gauche.",
    "Añade la velocidad de reproducción al panel izquierdo.")
  of 80: settingsText(
    "Hide the song panel, star rating and extra score details.",
    "Masque le panneau du morceau, les étoiles et les détails du score.",
    "Oculta el panel de la canción, las estrellas y los detalles de puntuación.")
  of 81: settingsText(
    "Move the side panels closer to the screen edges.",
    "Rapproche les panneaux latéraux des bords de l’écran.",
    "Acerca los paneles laterales a los bordes de la pantalla.")
  of 82: settingsText(
    "Cycle the grid and border through rainbow colours.",
    "Fais défiler les couleurs de l’arc-en-ciel sur la grille et le cadre.",
    "Alterna los colores del arcoíris en la cuadrícula y el borde.")
  of 83: settingsText(
    "Cycle the colours of in-game bars and highlights.",
    "Anime les couleurs des barres et des repères en jeu.",
    "Alterna los colores de las barras y los indicadores de juego.")
  of 84: settingsText(
    "Increase cursor travel for the same pen or absolute pointer movement.",
    "Augmente la course du curseur pour un même geste au stylet ou en mode absolu.",
    "Aumenta el recorrido del cursor para un mismo gesto con lápiz o en modo absoluto.")
  of 85: settingsText(
    "Select the colour, type a six-digit RGB code and press Enter.",
    "Sélectionne la couleur, saisis un code RVB à six chiffres et valide avec Entrée.",
    "Selecciona el color, escribe un código RGB de seis dígitos y pulsa Intro.")
  of 86: settingsText(
    "Keep a fixed colour or follow the rainbow, next note or combo.",
    "Garde une teinte fixe ou suis l’arc-en-ciel, la prochaine note ou le combo.",
    "Usa un color fijo o sigue el arcoíris, la próxima nota o el combo.")
  of 87: settingsText(
    "Reverse vertical movement for mouse and tablet input.",
    "Inverse le mouvement vertical de la souris et du stylet.",
    "Invierte el movimiento vertical del ratón y de la tableta.")
  of 88: settingsText(
    "Save cursor movement and note results for later playback.",
    "Enregistre les gestes du curseur et le résultat des notes pour les revoir.",
    "Guarda el movimiento del cursor y los resultados de las notas para verlos después.")
  of 89: settingsText(
    "Choose how often to sample the replay cursor, up to 240 times per second.",
    "Choisis la fréquence de capture du curseur, jusqu’à 240 fois par seconde.",
    "Elige con qué frecuencia se graba el cursor, hasta 240 veces por segundo.")
  of 90: settingsText(
    "Limit stored cursor samples. All hit and miss results are still recorded.",
    "Limite les positions enregistrées. Toutes les réussites et erreurs restent sauvegardées.",
    "Limita las posiciones guardadas. Se conservan todos los aciertos y fallos.")
  of 91: settingsText(
    "Lower the overall opacity to see notes through the trail.",
    "Baisse l’opacité pour voir les notes à travers la traînée.",
    "Reduce la opacidad para ver las notas a través de la estela.")
  of 92: settingsText(
    "Adjust trail width relative to the cursor size.",
    "Ajuste la largeur de la traînée par rapport à la taille du curseur.",
    "Ajusta el ancho de la estela en relación con el tamaño del cursor.")
  of 93: settingsText(
    "Choose a ring, burst or square for the hit effect.",
    "Choisis un anneau, un éclat ou un carré pour les réussites.",
    "Elige un anillo, destello o cuadrado para los aciertos.")
  of 94: settingsText(
    "Choose a ring, burst or square for the miss effect.",
    "Choisis un anneau, un éclat ou un carré pour les erreurs.",
    "Elige un anillo, destello o cuadrado para los fallos.")
  of 95: settingsText(
    "Change menu text and hints for this profile.",
    "Change la langue des menus et des conseils pour ce profil.",
    "Cambia el idioma de los menús y consejos de este perfil.")
  of 96: settingsText(
    "Resize menus and gameplay information for your display.",
    "Adapte la taille des menus et des informations en jeu à ton écran.",
    "Adapta el tamaño de los menús y los datos de juego a tu pantalla.")
  of 97: settingsText(
    "Show the current frame rate to check performance.",
    "Affiche les images par seconde pour vérifier les performances.",
    "Muestra los fotogramas por segundo para comprobar el rendimiento.")
  of 98: settingsText(
    "Share activity and song titles with Discord when online access is enabled.",
    "Partage ton activité et les titres joués sur Discord si l’accès en ligne est activé.",
    "Comparte tu actividad y las canciones en Discord si el acceso en línea está activo.")
  of 99: settingsText(
    "Use equal pen movement on both axes. Drag vertically to scroll lists.",
    "Utilise la même sensibilité sur les deux axes. Glisse verticalement pour défiler.",
    "Usa la misma sensibilidad en ambos ejes. Desliza verticalmente para desplazarte.")
  of 100: settingsText(
    "Rotate cross-jump notes by 45°. Stacks and streams stay upright.",
    "Incline les notes des sauts croisés à 45°. Les notes répétées et les streams restent droites.",
    "Gira las notas de saltos cruzados 45°. Las notas apiladas y los streams quedan rectos.")
  of 101: settingsText(
    "With Half ghost on, 0% keeps notes visible and 100% makes them disappear before the beat.",
    "En semi-fantôme, 0 % laisse les notes visibles et 100 % les fait disparaître avant le temps.",
    "Con el semifantasma, el 0 % deja las notas visibles y el 100 % las oculta antes del pulso.")
  of 102: settingsText(
    "Show the recorded modifiers while watching a replay.",
    "Affiche les mods utilisés pendant la lecture d’un replay.",
    "Muestra los modificadores usados al ver una repetición.")
  of 103: settingsText(
    "Fit more songs on screen at smaller UI scales.",
    "Affiche plus de morceaux quand tu réduis l’échelle de l’interface.",
    "Muestra más canciones al reducir la escala de la interfaz.")
  else: ""
