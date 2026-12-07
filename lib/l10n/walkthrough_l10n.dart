import '../data/services/walkthrough_progress_store.dart';
import 'app_localizations.dart';

/// Reactive sub-step state for onboarding Stage 3 (Smart Mode Dig -> Sow -> Water).
enum WalkthroughStage3SubStep { dig, sow, water }

/// Localized copy for Mayor Sunny's interactive walkthrough, progressive
/// coaching milestones, and Help modal guide across `en` (US/GB), `pt`, `es`,
/// `fr`, and `de`.
extension WalkthroughL10nX on AppLocalizations {
  String get _wtLang {
    final code = localeName.split(RegExp(r'[_-]')).first.toLowerCase();
    return switch (code) {
      'pt' || 'es' || 'fr' || 'de' => code,
      _ => 'en',
    };
  }

  String _pick({
    required String en,
    required String pt,
    required String es,
    required String fr,
    required String de,
  }) => switch (_wtLang) {
    'pt' => pt,
    'es' => es,
    'fr' => fr,
    'de' => de,
    _ => en,
  };

  String get walkthroughMayorName => _pick(
    en: 'Mayor Sunny',
    pt: 'Presidente Sunny',
    es: 'Alcaldesa Sunny',
    fr: 'Maire Sunny',
    de: 'Bürgermeisterin Sunny',
  );

  String walkthroughStageBadge(int stage, int total) => _pick(
    en: 'Stage $stage/$total',
    pt: 'Fase $stage/$total',
    es: 'Paso $stage/$total',
    fr: 'Étape $stage/$total',
    de: 'Schritt $stage/$total',
  );

  String get walkthroughShowMeBtn => _pick(
    en: 'Show Me',
    pt: 'Mostrar',
    es: 'Mostrar',
    fr: 'Montrer',
    de: "Zeig's mir",
  );

  String get walkthroughMinimizeTooltip => _pick(
    en: 'Minimize Guide',
    pt: 'Minimizar Guia',
    es: 'Minimizar Guía',
    fr: 'Réduire le Guide',
    de: 'Guide minimieren',
  );

  String get walkthroughExpandTooltip => _pick(
    en: 'Open Mayor Sunny Guide',
    pt: 'Abrir Guia da Presidente Sunny',
    es: 'Abrir Guía de la Alcaldesa Sunny',
    fr: 'Ouvrir le Guide du Maire Sunny',
    de: 'Bürgermeisterin Sunnys Guide öffnen',
  );

  String get walkthroughGotItBtn => _pick(
    en: 'Got it!',
    pt: 'Entendido!',
    es: '¡Entendido!',
    fr: 'Compris !',
    de: 'Verstanden!',
  );

  String get walkthroughKeepFarmingBtn => _pick(
    en: 'Keep Farming!',
    pt: 'Continuar a Cultivar!',
    es: '¡Seguir Cultivando!',
    fr: 'Continuer à Cultiver !',
    de: 'Weiter gärtnern!',
  );

  String get walkthroughLaunchBtn => _pick(
    en: 'Interactive Walkthrough',
    pt: 'Tutorial Interativo',
    es: 'Guía Interactiva',
    fr: 'Guide Interactif',
    de: 'Interaktive Einführung',
  );

  String get walkthroughProgressSummaryTitle => _pick(
    en: 'Progressive Farm Journey',
    pt: 'Jornada Progressiva da Quinta',
    es: 'Aprendizaje Progresivo',
    fr: 'Parcours Progressif',
    de: 'Schrittweiser Lernpfad',
  );

  String get walkthroughMayorGreeting => _pick(
    en: "Welcome to Solville! I'm Mayor Sunny — launch the Interactive Walkthrough anytime and I'll coach you live right on the farm.",
    pt: 'Bem-vindo a Solville! Sou a Presidente Sunny — inicia o Tutorial Interativo quando quiseres e eu guio-te passo a passo na quinta.',
    es: '¡Bienvenido a Solville! Soy la Alcaldesa Sunny: abre la Guía Interactiva cuando quieras y te guiaré paso a paso en tu granja.',
    fr: 'Bienvenue à Solville ! Je suis le Maire Sunny — lancez le Guide Interactif à tout moment pour apprendre pas à pas sur votre ferme.',
    de: 'Willkommen in Solville! Ich bin Bürgermeisterin Sunny — starte jederzeit die Interaktive Einführung für Live-Tipps auf dem Hof.',
  );

  String walkthroughStageTitle(int onboardingStep) => switch (onboardingStep) {
    0 => _pick(
      en: 'Harvest Your Ripe Tomato',
      pt: 'Colhe o Tomate Maduro',
      es: 'Cosecha tu Tomate Maduro',
      fr: 'Récoltez votre Tomate Mûre',
      de: 'Ernte deine reife Tomate',
    ),
    1 => _pick(
      en: 'Sell at the Market Stall',
      pt: 'Vende na Banca do Mercado',
      es: 'Vende en el Puesto del Mercado',
      fr: 'Vendez au Stand du Marché',
      de: 'Am Marktstand verkaufen',
    ),
    _ => _pick(
      en: 'Plant & Water in Smart Mode',
      pt: 'Semear e Regar no Modo Auto',
      es: 'Planta y Riega en Modo Auto',
      fr: 'Plantez et Arrosez (Mode Auto)',
      de: 'Säen & Gießen im Smart-Modus',
    ),
  };

  String walkthroughStageNarration(
    int onboardingStep, {
    required bool carryingCrate,
    WalkthroughStage3SubStep stage3SubStep = WalkthroughStage3SubStep.dig,
  }) {
    if (onboardingStep == 0) {
      return _pick(
        en: 'Tap the glowing ripe tomato bed to gather your first fresh crate!',
        pt: 'Toca no canteiro de tomate maduro a brilhar para colher a tua primeira caixa!',
        es: '¡Toca el tomate maduro brillante para recoger tu primera caja fresca!',
        fr: 'Touchez le plant de tomate mûr lumineux pour récolter votre première caisse !',
        de: 'Tippe auf das leuchtende reife Tomatenbeet, um deine erste Kiste zu ernten!',
      );
    }
    if (onboardingStep == 1) {
      if (carryingCrate) {
        return _pick(
          en: 'Nice harvest! Now tap the wooden Market Stall by the lane to stock your crate.',
          pt: 'Boa colheita! Agora toca na Banca de madeira junto à alameda para colocar a caixa.',
          es: '¡Buena cosecha! Ahora toca el Puesto de madera junto al camino para vender tu caja.',
          fr: 'Belle récolte ! Touchez maintenant le Stand en bois près de l’allée pour y déposer votre caisse.',
          de: 'Super Ernte! Tippe jetzt auf den hölzernen Marktstand am Weg, um die Kiste anzubieten.',
        );
      }
      return _pick(
        en: 'Tap the Market Stall so strolling villagers can buy your fresh produce!',
        pt: 'Toca na Banca do Mercado para que os aldeões comprem os teus produtos frescos!',
        es: '¡Toca el Puesto del Mercado para que los vecinos compren tu cosecha fresca!',
        fr: 'Touchez le Stand du Marché pour que les villageois achètent vos récoltes !',
        de: 'Tippe auf den Marktstand, damit Dorfbewohner deine frische Ernte kaufen!',
      );
    }
    return switch (stage3SubStep) {
      WalkthroughStage3SubStep.water => _pick(
        en: 'Almost there! Tap your newly planted sprout once more to water it.',
        pt: 'Quase pronto! Toca mais uma vez no rebento recém-semear para o regar.',
        es: '¡Casi listo! Toca tu brote recién plantado una vez más para regarlo.',
        fr: 'Presque fini ! Touchez votre jeune pousse encore une fois pour l’arroser.',
        de: 'Fast geschafft! Tippe noch einmal auf deinen frisch gesäten Sprössling zum Gießen.',
      ),
      WalkthroughStage3SubStep.sow => _pick(
        en: 'Great digging! Tap that tilled soil plot again to sow a seed.',
        pt: 'Boa escavação! Toca outra vez nesse canteiro lavrado para semear.',
        es: '¡Bien cavado! Toca esa tierra labrada otra vez para sembrar una semilla.',
        fr: 'Bien bêché ! Touchez à nouveau cette parcelle labourée pour semer une graine.',
        de: 'Gut gegraben! Tippe erneut auf das gelockerte Beet, um einen Samen zu säen.',
      ),
      WalkthroughStage3SubStep.dig => _pick(
        en: 'Smart Mode does it all! Tap an open plot 3× to Dig, Sow, and Water.',
        pt: 'O Modo Auto faz tudo! Toca 3× num talhão livre para Cavar, Semear e Regar.',
        es: '¡El Modo Auto lo hace todo! Toca 3× una parcela libre para Cavar, Sembrar y Regar.',
        fr: 'Le Mode Auto fait tout ! Touchez 3× une parcelle libre pour Bêcher, Semer et Arroser.',
        de: 'Der Smart-Modus kann alles! Tippe 3× auf ein freies Feld: Graben, Säen, Gießen.',
      ),
    };
  }

  String walkthroughActionCue(
    int onboardingStep, {
    WalkthroughStage3SubStep stage3SubStep = WalkthroughStage3SubStep.dig,
  }) {
    if (onboardingStep == 0) {
      return _pick(
        en: 'Tap ripe 🍅',
        pt: 'Tocar 🍅 maduro',
        es: 'Tocar 🍅 maduro',
        fr: 'Toucher 🍅 mûre',
        de: 'Reife 🍅 tippen',
      );
    }
    if (onboardingStep == 1) {
      return _pick(
        en: 'Tap Market Stall',
        pt: 'Tocar Banca',
        es: 'Tocar Puesto',
        fr: 'Toucher Stand',
        de: 'Marktstand tippen',
      );
    }
    return switch (stage3SubStep) {
      WalkthroughStage3SubStep.water => _pick(
        en: 'Tap to Water 💧',
        pt: 'Tocar p/ Regar 💧',
        es: 'Tocar p/ Regar 💧',
        fr: 'Toucher : Arroser 💧',
        de: 'Zum Gießen 💧',
      ),
      WalkthroughStage3SubStep.sow => _pick(
        en: 'Tap to Sow 🌱',
        pt: 'Tocar p/ Semear 🌱',
        es: 'Tocar p/ Sembrar 🌱',
        fr: 'Toucher : Semer 🌱',
        de: 'Zum Säen 🌱',
      ),
      WalkthroughStage3SubStep.dig => _pick(
        en: 'Dig → Sow → Water',
        pt: 'Cavar → Semear → Regar',
        es: 'Cavar → Sembrar → Regar',
        fr: 'Bêcher → Semer → Arroser',
        de: 'Graben → Säen → Gießen',
      ),
    };
  }

  String get walkthroughCelebrationTitle => _pick(
    en: "Hooray! You're a Solville Farmer!",
    pt: 'Viva! Já és Agricultor de Solville!',
    es: '¡Hurra! ¡Ya eres Granjero de Solville!',
    fr: 'Bravo ! Vous êtes Fermier à Solville !',
    de: 'Hurra! Du bist ein Solville-Bauer!',
  );

  String get walkthroughCelebrationBody => _pick(
    en: "Wonderful job! I'll pop by with helpful tips whenever you unlock Market Orders, Gear, Animals & Isle Expansions.",
    pt: 'Excelente trabalho! Vou aparecer com dicas úteis sempre que desbloqueares Encomendas, Equipamento, Animais e Expansões.',
    es: '¡Gran trabajo! Volveré con consejos útiles cuando desbloquees Pedidos, Equipo, Animales y Expansiones.',
    fr: 'Magnifique ! Je reviendrai avec des astuces à chaque nouveauté : Commandes, Outils, Animaux et Agrandissements.',
    de: 'Wunderbar gemacht! Ich melde mich mit neuen Tipps zu Dorf-Aufträgen, Ausrüstung, Tieren & Inselerweiterungen.',
  );

  String walkthroughMilestoneBadge(WalkthroughMilestone milestone) =>
      switch (milestone) {
        WalkthroughMilestone.marketOrders => _pick(
          en: 'Tip • Market',
          pt: 'Dica • Mercado',
          es: 'Consejo • Mercado',
          fr: 'Astuce • Marché',
          de: 'Tipp • Markt',
        ),
        WalkthroughMilestone.shopUpgrades => _pick(
          en: 'Tip • Town Shop',
          pt: 'Dica • Loja',
          es: 'Consejo • Tienda',
          fr: 'Astuce • Boutique',
          de: 'Tipp • Laden',
        ),
        WalkthroughMilestone.animalsAndKettle => _pick(
          en: 'Tip • Homestead',
          pt: 'Dica • Quinta',
          es: 'Consejo • Granja',
          fr: 'Astuce • Ferme',
          de: 'Tipp • Hof',
        ),
        WalkthroughMilestone.islandExpansion => _pick(
          en: 'Tip • Expansion',
          pt: 'Dica • Expansão',
          es: 'Consejo • Expansión',
          fr: 'Astuce • Expansion',
          de: 'Tipp • Ausbau',
        ),
      };

  String walkthroughMilestoneTitle(WalkthroughMilestone milestone) =>
      switch (milestone) {
        WalkthroughMilestone.marketOrders => _pick(
          en: 'Village Orders & Rush Hours',
          pt: 'Encomendas & Horas de Ponta',
          es: 'Pedidos del Pueblo y Horas Punta',
          fr: 'Commandes & Heures de Pointe',
          de: 'Dorf-Aufträge & Stoßzeiten',
        ),
        WalkthroughMilestone.shopUpgrades => _pick(
          en: 'Work Smarter with Gear',
          pt: 'Equipamento na Loja da Vila',
          es: 'Mejora tu Equipo en la Tienda',
          fr: 'Équipez-vous à la Boutique',
          de: 'Cleverer arbeiten mit Ausrüstung',
        ),
        WalkthroughMilestone.animalsAndKettle => _pick(
          en: 'Animals & Artisan Kettle',
          pt: 'Animais & Caldeirão Artesanal',
          es: 'Animales y Caldero Artesanal',
          fr: 'Animaux & Marmite Artisanale',
          de: 'Tiere & Handwerkskessel',
        ),
        WalkthroughMilestone.islandExpansion => _pick(
          en: 'Grow Your Sunny Isle',
          pt: 'Expande a Tua Ilha Ensolarada',
          es: 'Amplía tu Isla Soleada',
          fr: 'Agrandissez votre Île Ensoleillée',
          de: 'Vergrößere deine Sonneninsel',
        ),
      };

  String walkthroughMilestoneBody(WalkthroughMilestone milestone) =>
      switch (milestone) {
        WalkthroughMilestone.marketOrders => _pick(
          en: 'Open Market & Barn to fill Daily Requests & timed Express Orders for big bonus Sun Coins!',
          pt: 'Abre o Mercado e Celeiro para entregar Pedidos Diários e Encomendas Express com grandes bónus!',
          es: '¡Abre Mercado y Granero para completar Pedidos Diarios y Exprés con grandes recompensas!',
          fr: 'Ouvrez le Marché & Grange pour livrer Commandes du Jour et Express et gagner de gros bonus !',
          de: 'Öffne Markt & Scheune für Tages- und Expressaufträge mit extra Sonnenmünzen!',
        ),
        WalkthroughMilestone.shopUpgrades => _pick(
          en: 'Visit the Town Shop for Crate Gloves (carry 2× crates!), faster boots, and Strawberry seeds.',
          pt: 'Visita a Loja da Vila para Luvas (carrega 2× caixas!), botas rápidas e sementes de Morango.',
          es: 'Visita la Tienda del Pueblo para Guantes (¡lleva 2× cajas!), botas rápidas y semillas de Fresa.',
          fr: 'Visitez la Boutique pour des Gants (portez 2× caisses !), bottes rapides et graines de Fraises.',
          de: 'Schau im Dorfladen vorbei: Handschuhe (2× Kisten tragen!), flotte Stiefel & Erdbeersaat.',
        ),
        WalkthroughMilestone.animalsAndKettle => _pick(
          en: 'Build a Chicken Coop or Beehive from Builds, and simmer fresh crops in the Artisan Kettle!',
          pt: 'Constrói um Galinheiro ou Colmeia em Construções e cozinha colheitas no Caldeirão Artesanal!',
          es: '¡Construye un Gallinero o Colmena en Construcciones y cocina cosechas en el Caldero Artesanal!',
          fr: 'Construisez un Poulailler ou une Ruche et mijotez vos récoltes dans la Marmite Artisanale !',
          de: 'Baue einen Hühnerstall oder Bienenstock und koche Ernte im Handwerkskessel ein!',
        ),
        WalkthroughMilestone.islandExpansion => _pick(
          en: 'Need more plots? Open the Builds tab to expand your island from 11×11 into a lush estate.',
          pt: 'Precisas de mais espaço? Abre o separador Construções para expandir a ilha de 11×11.',
          es: '¿Necesitas más espacio? Abre la pestaña Construir para ampliar tu isla desde 11×11.',
          fr: 'Besoin de plus d’espace ? Ouvrez l’onglet Constructions pour agrandir votre île dès 11×11.',
          de: 'Mehr Platz gewünscht? Öffne den Bauen-Tab, um deine 11×11-Insel zu erweitern.',
        ),
      };

  String walkthroughMilestoneActionLabel(WalkthroughMilestone milestone) =>
      switch (milestone) {
        WalkthroughMilestone.marketOrders => _pick(
          en: 'View Market',
          pt: 'Ver Mercado',
          es: 'Ver Mercado',
          fr: 'Voir Marché',
          de: 'Zum Markt',
        ),
        WalkthroughMilestone.shopUpgrades => _pick(
          en: 'Open Town Shop',
          pt: 'Abrir Loja',
          es: 'Abrir Tienda',
          fr: 'Ouvrir Boutique',
          de: 'Zum Laden',
        ),
        WalkthroughMilestone.animalsAndKettle => _pick(
          en: 'Explore Builds',
          pt: 'Ver Construções',
          es: 'Ver Construcciones',
          fr: 'Voir Bâtiments',
          de: 'Bauten ansehen',
        ),
        WalkthroughMilestone.islandExpansion => _pick(
          en: 'Expand Isle',
          pt: 'Expandir Ilha',
          es: 'Ampliar Isla',
          fr: 'Agrandir l’Île',
          de: 'Insel erweitern',
        ),
      };

  List<(String title, String detail)> get walkthroughHelpSummarySteps =>
      <(String, String)>[
        (
          _pick(
            en: '1. Harvest & Carry',
            pt: '1. Colher e Levar',
            es: '1. Cosechar y Llevar',
            fr: '1. Récolter & Porter',
            de: '1. Ernten & Tragen',
          ),
          _pick(
            en: 'Tap ripe crops to gather crates.',
            pt: 'Toca em culturas maduras para recolher caixas.',
            es: 'Toca cultivos maduros para recoger cajas.',
            fr: 'Touchez les récoltes mûres pour prendre des caisses.',
            de: 'Tippe auf reife Pflanzen für Kisten.',
          ),
        ),
        (
          _pick(
            en: '2. Stock & Sell',
            pt: '2. Vender na Banca',
            es: '2. Vender en Puesto',
            fr: '2. Vendre au Stand',
            de: '2. Am Stand verkaufen',
          ),
          _pick(
            en: 'Tap the Market Stall to earn Sun Coins.',
            pt: 'Toca na Banca do Mercado para ganhar Moedas de Sol.',
            es: 'Toca el Puesto del Mercado para ganar Monedas.',
            fr: 'Touchez le Stand du Marché pour gagner des Pièces.',
            de: 'Tippe auf den Marktstand für Sonnenmünzen.',
          ),
        ),
        (
          _pick(
            en: '3. Smart Mode Loop',
            pt: '3. Ciclo Modo Auto',
            es: '3. Bucle Modo Auto',
            fr: '3. Boucle Mode Auto',
            de: '3. Smart-Modus',
          ),
          _pick(
            en: 'Tap an empty plot 3× to Dig, Plant & Water.',
            pt: 'Toca 3× num espaço livre para Cavar, Semear e Regar.',
            es: 'Toca 3× una parcela para Cavar, Sembrar y Regar.',
            fr: 'Touchez 3× une case pour Bêcher, Semer et Arroser.',
            de: 'Tippe 3× auf ein Feld: Graben, Säen & Gießen.',
          ),
        ),
        (
          _pick(
            en: '4. Progressive Unlocks',
            pt: '4. Desbloqueios Progressivos',
            es: '4. Avance Progresivo',
            fr: '4. Évolution Progressive',
            de: '4. Schrittweise Extras',
          ),
          _pick(
            en: 'Market Orders, Shop Gear, Animals & Isle Expansions.',
            pt: 'Encomendas, Equipamento, Animais e Expansões da Ilha.',
            es: 'Pedidos del Pueblo, Equipo, Animales y Expansiones.',
            fr: 'Commandes, Équipement, Animaux et Agrandissements.',
            de: 'Dorf-Aufträge, Ausrüstung, Tiere & Inselerweiterung.',
          ),
        ),
      ];
}
