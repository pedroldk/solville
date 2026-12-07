import 'app_localizations.dart';

/// Feedback mood / category options shown in the Feedback & Suggestions modal.
enum FeedbackMood { loveIt, idea, bug, suggestion }

/// Feedback topic tags shown in the Feedback & Suggestions modal.
enum FeedbackTopic { gameplay, crops, animals, audioVisuals, controls }

/// Localized strings for User Feedback, Social Postcard Sharing, Cozy Family
/// Mode, Kid-Safe Farm Name presets, and Daily Family Together prompts.
///
/// Covers `en` (US/GB), `pt`, `es`, `fr`, and `de` without modifying `.arb` files.
extension CommunityL10nX on AppLocalizations {
  String get _lang {
    final lower = localeName.toLowerCase();
    if (lower.startsWith('pt')) return 'pt';
    if (lower.startsWith('es')) return 'es';
    if (lower.startsWith('fr')) return 'fr';
    if (lower.startsWith('de')) return 'de';
    return 'en';
  }

  bool get _isGb => localeName.toLowerCase().contains('gb');

  // ---------------------------------------------------------------------------
  // Entry-Point Buttons (Homestead, Day Stats, Trophy Cabinet)
  // ---------------------------------------------------------------------------

  String get communitySendFeedbackBtn => switch (_lang) {
    'pt' => 'Enviar Opinião',
    'es' => 'Enviar Opinión',
    'fr' => 'Donner un Avis',
    'de' => 'Feedback senden',
    _ => 'Send Feedback',
  };

  String get communitySharePostcardBtn => switch (_lang) {
    'pt' => 'Partilhar Postal',
    'es' => 'Compartir Postal',
    'fr' => 'Partager Carte',
    'de' => 'Postkarte teilen',
    _ => 'Share Farm Postcard',
  };

  String get communityShareDayRecapBtn => switch (_lang) {
    'pt' => 'Partilhar Resumo',
    'es' => 'Compartir Resumen',
    'fr' => 'Partager Bilan',
    'de' => 'Tagesbericht teilen',
    _ => 'Share Day Recap',
  };

  String get communityShareTrophiesBtn => switch (_lang) {
    'pt' => 'Partilhar Troféus',
    'es' => 'Compartir Trofeos',
    'fr' => 'Partager Trophées',
    'de' => 'Trophäen teilen',
    _ => 'Share Trophies',
  };

  // ---------------------------------------------------------------------------
  // Cozy Family Mode & Kid-Safe Farm Names
  // ---------------------------------------------------------------------------

  String get familyModeHeading => switch (_lang) {
    'pt' => 'Modo Família Aconchegante',
    'es' => 'Modo Familia Acogedor',
    'fr' => 'Mode Famille Douillet',
    'de' => 'Gemütlicher Familienmodus',
    _ => 'Cozy Family Mode',
  };

  String get familyModeToggleTitle => switch (_lang) {
    'pt' => 'Ritmo relaxado para jogar em família',
    'es' => 'Ritmo relajado para jugar en familia',
    'fr' => 'Rythme apaisé pour jouer en famille',
    'de' => 'Entspanntes Tempo für gemeinsame Familienzeit',
    _ => 'Unhurried pace for playing together',
  };

  String get familyModeToggleSubtitle => switch (_lang) {
    'pt' =>
      'O solo seca 45% mais devagar e os Pedidos Expresso duram +40% tempo — sem pressas para pais e crianças!',
    'es' =>
      'La tierra se seca un 45% más lento y los Pedidos Exprés duran un 40% más — ¡sin prisas para jugar juntos!',
    'fr' =>
      'Le sol sèche 45 % moins vite et les Commandes Express durent 40 % plus longtemps — sans stress en famille !',
    'de' =>
      'Beete trocknen 45 % langsamer und Express-Bestellungen laufen 40 % langsamer ab — entspannt zusammen spielen!',
    _ =>
      'Soil dries 45% slower and Express Orders count down 40% slower so parents & kids can farm unhurried!',
  };

  String get familyModeActiveBadge => switch (_lang) {
    'pt' => '👨‍👩‍👧‍👦 Família Ativa',
    'es' => '👨‍👩‍👧‍👦 Familia Activa',
    'fr' => '👨‍👩‍👧‍👦 Famille Active',
    'de' => '👨‍👩‍👧‍👦 Familie Aktiv',
    _ => '👨‍👩‍👧‍👦 Family Mode On',
  };

  String get familyFarmNameHeading => switch (_lang) {
    'pt' => 'Nome da Quinta (seguro para crianças)',
    'es' => 'Nombre de la Granja (seguro para niños)',
    'fr' => 'Nom de la Ferme (adapté aux enfants)',
    'de' => 'Hofname (kinderfreundlich)',
    _ => 'Family Farm Name (kid-safe presets)',
  };

  String familyFarmNamePreset(int index) {
    final safe = index.clamp(0, 7);
    return switch (_lang) {
      'pt' => const <String>[
        'Quinta Prado do Sol',
        'Ilha das Bagas',
        'Enseada Arco-Íris',
        'Vale das Abelhas',
        'Jardim das Estrelas',
        'Ribeiro do Trevo',
        'Baía dos Girassóis',
        'Colina da Bolota',
      ][safe],
      'es' => const <String>[
        'Granja Prado del Sol',
        'Isla de las Bayas',
        'Cala Arcoíris',
        'Rincón de la Miel',
        'Jardín Estelar',
        'Arroyo del Trébol',
        'Bahía Girasol',
        'Colina Bellota',
      ][safe],
      'fr' => const <String>[
        'Ferme Pré Ensoleillé',
        'Île aux Baies',
        'Anse Arc-en-Ciel',
        'Vallon des Abeilles',
        'Jardin Étoilé',
        'Ruisseau du Trèfle',
        'Baie des Tournesols',
        'Colline aux Glands',
      ][safe],
      'de' => const <String>[
        'Sonnenwiesen-Hof',
        'Beeren-Insel',
        'Regenbogen-Bucht',
        'Honigbienen-Tal',
        'Sternenlicht-Garten',
        'Kleebach-Hof',
        'Sonnenblumen-Bucht',
        'Eichelhügel-Hof',
      ][safe],
      _ => const <String>[
        'Sunny Meadow Farm',
        'Berry Patch Isle',
        'Rainbow Sprout Cove',
        'Honeybee Hollow',
        'Starlight Garden',
        'Clover Creek Farm',
        'Sunflower Bay',
        'Acorn Hill Farm',
      ][safe],
    };
  }

  // ---------------------------------------------------------------------------
  // Daily "Play Together" Family Activities
  // ---------------------------------------------------------------------------

  String get familyTogetherHeading => switch (_lang) {
    'pt' => 'Jogar Juntos Hoje',
    'es' => 'Jugar Juntos Hoy',
    'fr' => 'Jouer Ensemble Aujourd’hui',
    'de' => 'Heute zusammen spielen',
    _ => 'Play Together Today',
  };

  String get familyTogetherDoneLabel => switch (_lang) {
    'pt' => 'Feito em família ✓',
    'es' => '¡Hecho en familia! ✓',
    'fr' => 'Fait en famille ✓',
    'de' => 'Zusammen geschafft ✓',
    _ => 'Done together ✓',
  };

  String get familyTogetherTapHint => switch (_lang) {
    'pt' => 'Toca quando completarem juntos',
    'es' => 'Toca cuando lo completéis juntos',
    'fr' => 'Touchez une fois terminé ensemble',
    'de' => 'Tippen, wenn ihr es zusammen geschafft habt',
    _ => 'Tap to check off together',
  };

  String familyTogetherPrompt(int promptIndex) {
    final safe = promptIndex.clamp(0, 5);
    return switch (_lang) {
      'pt' => const <String>[
        'Reguem 3 canteiros com sede à vez!',
        'Encontrem uma borboleta no prado e toquem-lhe juntos!',
        'Colham um cesto maduro e escolham quem o leva à banca!',
        'Vejam o pedido do aldeão do dia e planeiem a colheita!',
        'Mudem a música ambiente e imaginem uma história para a quinta!',
        'Coloquem ou admirem um objeto bonito na ilha!',
      ][safe],
      'es' => const <String>[
        '¡Regad 3 bancales sedientos por turnos!',
        '¡Buscad juntos una mariposa en el prado y tocadla!',
        '¡Cosechad una caja madura y decidid quién la lleva al puesto!',
        '¡Mirad el pedido del vecino de hoy y planead la cosecha!',
        '¡Cambiad la música del hogar e inventad una historia de la granja!',
        '¡Colocad o admirad una decoración acogedora en la isla!',
      ][safe],
      'fr' => const <String>[
        'Arrosez 3 parcelles assoiffées à tour de rôle !',
        'Repérez ensemble un papillon dans la prairie et touchez-le !',
        'Récoltez une caisse mûre et choisissez qui l’apporte à l’étal !',
        'Lisez la commande du villageois du jour et planifiez ensemble !',
        'Changez la mélodie et inventez une petite histoire de la ferme !',
        'Placez ou admirez une jolie décoration sur votre île !',
      ][safe],
      'de' => const <String>[
        'Gießt abwechselnd 3 durstige Gartenbeete!',
        'Sucht gemeinsam einen Wiesen-Schmetterling und tippt ihn an!',
        'Erntet eine reife Kiste und bringt sie zum Marktstand!',
        'Schaut euch die heutige Dorf-Bestellung an und plant zusammen!',
        'Wechselt die Musik und erfindet eine kleine Hofgeschichte!',
        'Platziert oder bewundert eine gemütliche Deko auf der Insel!',
      ][safe],
      _ => const <String>[
        'Take turns watering 3 thirsty garden beds!',
        'Spot a fluttering meadow butterfly and boop it together!',
        'Harvest a ripe crate and decide who delivers it to the stall!',
        'Check today’s villager order and plan the harvest together!',
        'Switch the cozy soundscape and make up a farm story!',
        'Place or admire a cozy decoration on your sunny isle!',
      ][safe],
    };
  }

  // ---------------------------------------------------------------------------
  // Feedback & Suggestions Modal
  // ---------------------------------------------------------------------------

  String get feedbackTitle => switch (_lang) {
    'pt' => 'Opinião & Sugestões',
    'es' => 'Opinión y Sugerencias',
    'fr' => 'Avis & Suggestions',
    'de' => 'Feedback & Ideen',
    _ => 'Feedback & Suggestions',
  };

  String get feedbackSubtitle => switch (_lang) {
    'pt' =>
      'Ajuda-nos a tornar Solville ainda mais acolhedor! Sem rastreio nem recolha oculta de dados.',
    'es' =>
      '¡Ayúdanos a hacer Solville aún más acogedor! Sin rastreo ni recopilación oculta de datos.',
    'fr' =>
      'Aidez-nous à rendre Solville encore plus doux ! Zéro suivi ni collecte cachée.',
    'de' =>
      'Hilf uns, Solville noch gemütlicher zu machen! Kein Tracking, keine versteckte Datensammlung.',
    _ =>
      'Help shape cozy updates for Solville! Zero tracking, zero analytics — only what you choose to send.',
  };

  String get feedbackMoodHeading => switch (_lang) {
    'pt' => 'Tipo de mensagem',
    'es' => 'Tipo de mensaje',
    'fr' => 'Type de message',
    'de' => 'Art der Nachricht',
    _ => 'How does it feel?',
  };

  String feedbackMoodLabel(FeedbackMood mood) => switch (mood) {
    FeedbackMood.loveIt => switch (_lang) {
      'pt' => '💖 Adoro',
      'es' => '💖 Me encanta',
      'fr' => '💖 J’adore',
      'de' => '💖 Gefällt mir',
      _ => '💖 Love it',
    },
    FeedbackMood.idea => switch (_lang) {
      'pt' => '💡 Ideia',
      'es' => '💡 Idea',
      'fr' => '💡 Idée',
      'de' => '💡 Idee',
      _ => '💡 Idea',
    },
    FeedbackMood.bug => switch (_lang) {
      'pt' => '🐞 Erro',
      'es' => '🐞 Fallo',
      'fr' => '🐞 Bug',
      'de' => '🐞 Fehler',
      _ => '🐞 Bug',
    },
    FeedbackMood.suggestion => switch (_lang) {
      'pt' => '🌱 Sugestão',
      'es' => '🌱 Sugerencia',
      'fr' => '🌱 Suggestion',
      'de' => '🌱 Vorschlag',
      _ => '🌱 Suggestion',
    },
  };

  String get feedbackTopicHeading => switch (_lang) {
    'pt' => 'Tema',
    'es' => 'Tema',
    'fr' => 'Sujet',
    'de' => 'Thema',
    _ => 'Topic',
  };

  String feedbackTopicLabel(FeedbackTopic topic) => switch (topic) {
    FeedbackTopic.gameplay => switch (_lang) {
      'pt' => 'Jogabilidade',
      'es' => 'Jugabilidad',
      'fr' => 'Gameplay',
      'de' => 'Gameplay',
      _ => 'Gameplay',
    },
    FeedbackTopic.crops => switch (_lang) {
      'pt' => 'Culturas',
      'es' => 'Cultivos',
      'fr' => 'Cultures',
      'de' => 'Pflanzen',
      _ => 'Crops',
    },
    FeedbackTopic.animals => switch (_lang) {
      'pt' => 'Animais',
      'es' => 'Animales',
      'fr' => 'Animaux',
      'de' => 'Tiere',
      _ => 'Animals',
    },
    FeedbackTopic.audioVisuals => switch (_lang) {
      'pt' => 'Som & Visuais',
      'es' => 'Audio y Visuales',
      'fr' => 'Son & Visuels',
      'de' => 'Audio & Grafik',
      _ => 'Audio & Visuals',
    },
    FeedbackTopic.controls => switch (_lang) {
      'pt' => 'Controlos',
      'es' => 'Controles',
      'fr' => 'Contrôles',
      'de' => 'Steuerung',
      _ => 'Controls',
    },
  };

  String get feedbackMessageLabel => switch (_lang) {
    'pt' => 'A tua mensagem',
    'es' => 'Tu mensaje',
    'fr' => 'Votre message',
    'de' => 'Deine Nachricht',
    _ => 'Your note or suggestion',
  };

  String get feedbackMessageHint => switch (_lang) {
    'pt' => 'Conta-nos o que gostavas de ver na quinta...',
    'es' => 'Cuéntanos qué te gustaría ver en la granja...',
    'fr' => 'Dites-nous ce que vous aimeriez voir à la ferme...',
    'de' => 'Erzähl uns, was du dir auf dem Hof wünschst...',
    _ => 'Share an idea, cozy wish, or bug you noticed (no personal info needed)...',
  };

  String get feedbackEmptyWarning => switch (_lang) {
    'pt' => 'Escreve uma pequena nota antes de enviar.',
    'es' => 'Escribe una breve nota antes de enviar.',
    'fr' => 'Écrivez un petit mot avant d’envoyer.',
    'de' => 'Bitte schreibe kurz etwas, bevor du sendest.',
    _ => 'Please write a short note before sending.',
  };

  String get feedbackDiagnosticsHeading => switch (_lang) {
    'pt' => 'Resumo incluído (sem dados pessoais)',
    'es' => 'Resumen incluido (sin datos personales)',
    'fr' => 'Résumé inclus (sans données personnelles)',
    'de' => 'Enthaltene Info (ohne persönliche Daten)',
    _ => 'Included snapshot (zero personal data)',
  };

  String get feedbackCopyBtn => switch (_lang) {
    'pt' => 'Copiar Texto',
    'es' => 'Copiar Texto',
    'fr' => 'Copier le Texte',
    'de' => 'Text kopieren',
    _ => 'Copy Feedback',
  };

  String get feedbackSendEmailBtn => switch (_lang) {
    'pt' => 'Enviar por Email',
    'es' => 'Enviar por Correo',
    'fr' => 'Envoyer par E-mail',
    'de' => 'Per E-Mail senden',
    _ => 'Send via Email',
  };

  String get feedbackCopiedStatus => switch (_lang) {
    'pt' => 'Opinião copiada para a área de transferência!',
    'es' => '¡Opinión copiada al portapapeles!',
    'fr' => 'Avis copié dans le presse-papiers !',
    'de' => 'Feedback in die Zwischenablage kopiert!',
    _ => 'Feedback copied to clipboard!',
  };

  String get feedbackEmailLaunchedStatus => switch (_lang) {
    'pt' => 'A abrir a app de email para enviar para solal.studios.contact@gmail.com.',
    'es' => 'Abriendo tu app de correo para enviar a solal.studios.contact@gmail.com.',
    'fr' => 'Ouverture de votre messagerie vers solal.studios.contact@gmail.com.',
    'de' => 'E-Mail-App wird für solal.studios.contact@gmail.com geöffnet.',
    _ => 'Opening your email app for solal.studios.contact@gmail.com.',
  };

  String get feedbackEmailFallbackStatus => switch (_lang) {
    'pt' =>
      'Sem app de email disponível — rascunho copiado! Envia para solal.studios.contact@gmail.com.',
    'es' =>
      'Sin app de correo disponible — ¡borrador copiado! Envíalo a solal.studios.contact@gmail.com.',
    'fr' =>
      'Aucune app mail détectée — brouillon copié ! Envoyez-le à solal.studios.contact@gmail.com.',
    'de' =>
      'Keine E-Mail-App gefunden — Entwurf kopiert! Sende ihn an solal.studios.contact@gmail.com.',
    _ =>
      'No email app found — draft copied to clipboard for solal.studios.contact@gmail.com!',
  };

  // ---------------------------------------------------------------------------
  // Shareable Farm Postcard & Trophy Showcase Modal
  // ---------------------------------------------------------------------------

  String postcardTitle({required bool trophyMode}) => switch (_lang) {
    'pt' => trophyMode ? 'Postal de Troféus' : 'Postal da Quinta',
    'es' => trophyMode ? 'Postal de Trofeos' : 'Postal de la Granja',
    'fr' => trophyMode ? 'Carte des Trophées' : 'Carte Postale de Ferme',
    'de' => trophyMode ? 'Trophäen-Postkarte' : 'Hof-Postkarte',
    _ => trophyMode ? 'Trophy Showcase Postcard' : 'Farm Postcard',
  };

  String get postcardModeFarmLabel => switch (_lang) {
    'pt' => '🏡 Quinta',
    'es' => '🏡 Granja',
    'fr' => '🏡 Ferme',
    'de' => '🏡 Hof',
    _ => '🏡 Farm Recap',
  };

  String get postcardModeTrophyLabel => switch (_lang) {
    'pt' => '🏆 Troféus',
    'es' => '🏆 Trofeos',
    'fr' => '🏆 Trophées',
    'de' => '🏆 Trophäen',
    _ => '🏆 Trophies',
  };

  String postcardDayLabel(int day) => switch (_lang) {
    'pt' => 'Dia $day',
    'es' => 'Día $day',
    'fr' => 'Jour $day',
    'de' => 'Tag $day',
    _ => 'Day $day',
  };

  String get postcardHarvestsLabel => switch (_lang) {
    'pt' => 'Colheitas',
    'es' => 'Cosechas',
    'fr' => 'Récoltes',
    'de' => 'Ernten',
    _ => _isGb ? 'Harvests' : 'Harvests',
  };

  String get postcardTrophiesLabel => switch (_lang) {
    'pt' => 'Troféus',
    'es' => 'Trofeos',
    'fr' => 'Trophées',
    'de' => 'Trophäen',
    _ => 'Trophies',
  };

  String get postcardSolsLabel => switch (_lang) {
    'pt' => 'Sóis',
    'es' => 'Soles',
    'fr' => 'Sols',
    'de' => 'Sols',
    _ => 'Sols',
  };

  String get postcardNoTrophiesYet => switch (_lang) {
    'pt' => 'A primeira medalha está quase a brilhar!',
    'es' => '¡Tu primer trofeo está muy cerca de brillar!',
    'fr' => 'Votre premier trophée brillera très bientôt !',
    'de' => 'Deine erste Trophäe glänzt schon bald!',
    _ => 'Your first milestone badge is waiting to shine!',
  };

  String get postcardShareBtn => switch (_lang) {
    'pt' => 'Partilhar Postal',
    'es' => 'Compartir Postal',
    'fr' => 'Partager la Carte',
    'de' => 'Postkarte teilen',
    _ => 'Share Postcard',
  };

  String get postcardCopyTextBtn => switch (_lang) {
    'pt' => 'Copiar Texto',
    'es' => 'Copiar Texto',
    'fr' => 'Copier Texte',
    'de' => 'Text kopieren',
    _ => 'Copy Text',
  };

  String get postcardSavePngBtn => switch (_lang) {
    'pt' => 'Guardar PNG',
    'es' => 'Guardar PNG',
    'fr' => 'Enregistrer PNG',
    'de' => 'PNG speichern',
    _ => 'Save Postcard PNG',
  };

  String get postcardSharedNativeStatus => switch (_lang) {
    'pt' => 'Partilha aberta! Mostra o teu postal acolhedor.',
    'es' => '¡Menú de compartir abierto!',
    'fr' => 'Partage ouvert ! Montrez votre carte douillette.',
    'de' => 'Teilen-Menü geöffnet!',
    _ => 'Share sheet opened!',
  };

  String get postcardCopiedStatus => switch (_lang) {
    'pt' => 'Texto do postal copiado para a área de transferência!',
    'es' => '¡Texto de la postal copiado al portapapeles!',
    'fr' => 'Texte de la carte copié dans le presse-papiers !',
    'de' => 'Postkartentext in die Zwischenablage kopiert!',
    _ => 'Postcard text copied to clipboard!',
  };

  String postcardSavedPngStatus(String path) => switch (_lang) {
    'pt' => 'Postal PNG guardado em: $path',
    'es' => 'Postal PNG guardada en: $path',
    'fr' => 'Carte PNG enregistrée : $path',
    'de' => 'Postkarte als PNG gespeichert: $path',
    _ => 'Saved postcard PNG to $path',
  };

  String get postcardSaveUnavailableStatus => switch (_lang) {
    'pt' => 'Exportação PNG não suportada aqui — usa Copiar Texto.',
    'es' => 'Exportación PNG no disponible aquí — usa Copiar Texto.',
    'fr' => 'Export PNG indisponible ici — utilisez Copier Texte.',
    'de' => 'PNG-Export hier nicht verfügbar — nutze Text kopieren.',
    _ => 'PNG export is unavailable on this platform — text copied instead!',
  };
}
