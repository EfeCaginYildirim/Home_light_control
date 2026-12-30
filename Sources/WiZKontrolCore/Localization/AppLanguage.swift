import Foundation

public enum AppLanguage: String, CaseIterable, Identifiable, Sendable {
    case system = "system"
    case turkish = "tr"
    case english = "en"
    case french = "fr"

    public var id: String { rawValue }
    public var displayName: String {
        switch self {
        case .system:
            let systemLanguage = Self.systemDefault
            return "\(systemLanguage.text("Sistem dili")) (\(systemLanguage.displayName))"
        case .turkish: return "Türkçe"
        case .english: return "English"
        case .french: return "Français"
        }
    }

    static let defaultsKey = "appLanguage"

    public static var saved: AppLanguage { saved(in: .standard) }

    static func saved(in defaults: UserDefaults) -> AppLanguage {
        guard let value = defaults.string(forKey: defaultsKey) else { return .system }
        return AppLanguage(rawValue: value) ?? .system
    }

    public static var systemDefault: AppLanguage {
        let identifier = Locale.preferredLanguages.first ?? Locale.current.identifier
        let code = Locale(identifier: identifier).language.languageCode?.identifier ?? "en"
        return AppLanguage(rawValue: code) ?? .english
    }

    public var resolved: AppLanguage {
        self == .system ? Self.systemDefault : self
    }

    static func hasTranslation(for key: String) -> Bool { translations[key] != nil }

    public func text(_ key: String) -> String {
        guard let translations = translations[key] else { return key }
        switch resolved {
        case .system: return translations.1
        case .turkish: return translations.0
        case .english: return translations.1
        case .french: return translations.2
        }
    }

    public func format(_ key: String, _ arguments: CVarArg...) -> String {
        String(format: text(key), locale: Locale(identifier: resolved.rawValue), arguments: arguments)
    }
}

private let translations: [String: (String, String, String)] = [
    "Home Light Control": ("Home Light Control", "Home Light Control", "Home Light Control"),
    "Sistem dili": ("Sistem dili", "System language", "Langue du système"),
    "Ampul kontrolleri": ("Ampul kontrolleri", "Light controls", "Commandes des lumières"),
    "Ayrıntılı kontroller": ("Ayrıntılı kontroller", "Detailed controls", "Commandes détaillées"),
    "Renk ve ayrıntılı kontroller": ("Renk ve ayrıntılı kontroller", "Color and detailed controls", "Couleurs et commandes détaillées"),
    "Genel": ("Genel", "General", "Général"),
    "Uygulama dili": ("Uygulama dili", "App language", "Langue de l’application"),
    "Akıllı ışıklar": ("Akıllı ışıklar", "Smart lights", "Éclairages connectés"),
    "ampul bağlı sayısı %d": ("%d ampul bağlı", "%d lights connected", "%d lumières connectées"),
    "ampul aranıyor": ("Akıllı ışıklar aranıyor…", "Finding smart lights…", "Recherche des éclairages…"),
    "WiZ ampulleri aranıyor…": ("Akıllı ışıklar aranıyor…", "Finding smart lights…", "Recherche des éclairages…"),
    "Yeniden tara": ("Yeniden tara", "Refresh lights", "Actualiser les lumières"),
    "Ampulleri yeniden tara": ("Ampulleri yeniden tara", "Refresh lights", "Actualiser les lumières"),
    "Ampul bulunamadı": ("Ampul bulunamadı", "No lights found", "Aucune lumière trouvée"),
    "Mac'in ve WiZ ampullerinin aynı Wi-Fi ağına bağlı olduğundan emin ol.": ("Mac'in ve ışıkların aynı Wi-Fi ağına bağlı olduğundan emin ol.", "Make sure your Mac and lights are on the same Wi-Fi network.", "Vérifiez que votre Mac et vos lumières sont sur le même réseau Wi-Fi."),
    "Yerel ağ bağlantısı": ("Yerel ağ bağlantısı", "Local network", "Réseau local"),
    "Tümünü kapat": ("Tümünü kapat", "Turn all off", "Tout éteindre"),
    "Tümünü aç": ("Tümünü aç", "Turn all on", "Tout allumer"),
    "Güncellemeleri denetle": ("Güncellemeleri denetle", "Check for updates", "Rechercher des mises à jour"),
    "Ayarlar": ("Ayarlar", "Settings", "Réglages"),
    "Bağlantı ayarları": ("Bağlantı ayarları", "Connection settings", "Réglages de connexion"),
    "Renk, parlaklık ve beyaz tonu her ampul kartından ayarlanır.": ("Renk, parlaklık ve beyaz tonu her ışık kartından ayarlanır.", "Adjust color, brightness, and white temperature on each light card.", "Réglez la couleur, la luminosité et la température du blanc sur chaque carte."),
    "Rahatla": ("Rahatla", "Relax", "Détente"),
    "Odak": ("Odak", "Focus", "Concentration"),
    "Gece": ("Gece", "Night", "Nuit"),
    "Preset ekle": ("Preset ekle", "Add preset", "Ajouter"),
    "Yeni preset": ("Yeni preset", "New preset", "Nouveau préréglage"),
    "Preseti düzenle": ("Preseti düzenle", "Edit preset", "Modifier le préréglage"),
    "Preset adı": ("Preset adı", "Preset name", "Nom du préréglage"),
    "Işık türü": ("Işık türü", "Light type", "Type de lumière"),
    "Beyaz": ("Beyaz", "White", "Blanc"),
    "Kaydet": ("Kaydet", "Save", "Enregistrer"),
    "Sil": ("Sil", "Delete", "Supprimer"),
    "Renk": ("Renk", "Color", "Couleur"),
    "Renk seç": ("Renk seç", "Choose color", "Choisir la couleur"),
    "Ampul rengini seç": ("Işık rengini seç", "Choose light color", "Choisir la couleur de la lumière"),
    "Ampul adı": ("Işık adı", "Light name", "Nom de la lumière"),
    "Ampul adını kaydet": ("Işık adını kaydet", "Save light name", "Enregistrer le nom"),
    "Ampul adını düzenle — bu Mac'te WiZ Kontrol için kaydedilir": ("Işık adını düzenle — bu Mac'te saklanır", "Edit light name — saved on this Mac", "Modifier le nom — enregistré sur ce Mac"),
    "Vazgeç": ("Vazgeç", "Cancel", "Annuler"),
    "Ampul adı boş olamaz.": ("Işık adı boş olamaz.", "Light name cannot be empty.", "Le nom ne peut pas être vide."),
    "%d ampul": ("%d ampul", "%d lights", "%d lumières"),
    "WiZ ampulleri yerel ağda ara": ("WiZ ışıklarını yerel ağda ara", "Find WiZ lights on the local network", "Rechercher les lumières WiZ sur le réseau local"),
    "WiZ yerel imza anahtarı": ("WiZ yerel imza anahtarı", "WiZ local signing key", "Clé de signature locale WiZ"),
    "WiZ JSON dosyasını içe aktar": ("WiZ JSON dosyasını içe aktar", "Import WiZ JSON file", "Importer le fichier JSON WiZ"),
    "Bu uyarı, WiZ evinin doğrulanmış yerel komut istediğini gösterir. WiZ uygulamasında Settings → Current Home → Integrations → Local integrations bölümünden bağlantı oluştur; bağlantıyı tarayıcıda açıp JSON dosyasını indir.": ("Bazı WiZ evlerinde yerel komutlar için imza anahtarı gerekir. WiZ uygulamasında Settings → Current Home → Integrations → Local integrations bölümünden dışa aktarım bağlantısı oluşturup JSON dosyasını indir.", "Some WiZ homes require a signing key for local commands. In the WiZ app, open Settings → Current Home → Integrations → Local integrations, create an export link, and download its JSON file.", "Certains foyers WiZ exigent une clé de signature pour les commandes locales. Dans l’application WiZ, ouvrez Settings → Current Home → Integrations → Local integrations, créez un lien d’export et téléchargez le fichier JSON."),
    "Dışa aktarım bağlantısı 15 dakika geçerli. Anahtar bu Mac'in Anahtar Zinciri'nde saklanır. WiZ uygulamasındaki Settings → Current Home → Security alanında yerel iletişim açık olmalı.": ("Dışa aktarım bağlantısı 15 dakika geçerli. Anahtar bu Mac'in Anahtar Zinciri'nde saklanır. WiZ uygulamasında Settings → Current Home → Security bölümünde yerel iletişimi aç.", "The export link is valid for 15 minutes. The key is stored in this Mac’s Keychain. Enable local communication in WiZ app → Settings → Current Home → Security.", "Le lien d’export expire après 15 minutes. La clé est stockée dans le trousseau de ce Mac. Activez la communication locale dans l’application WiZ → Settings → Current Home → Security."),
    "Anahtarı elle eklemek istersen:": ("Anahtarı elle eklemek istersen:", "Or enter the key manually:", "Ou saisissez la clé manuellement :"),
    "32 karakterlik anahtar": ("32 karakterlik anahtar", "32-character key", "Clé de 32 caractères"),
    "Anahtarı güvenle kaydet": ("Anahtarı güvenle kaydet", "Save key securely", "Enregistrer la clé en sécurité"),
    "Home Assistant": ("Home Assistant", "Home Assistant", "Home Assistant"),
    "Home Assistant bağlantısı": ("Home Assistant bağlantısı", "Home Assistant connection", "Connexion Home Assistant"),
    "Home Assistant; WiZ, Hue, LIFX, IKEA, Tapo, Yeelight ve desteklediği diğer ışıkları bu uygulamaya bağlayabilir. Önce ampulleri Home Assistant'a ekle.": ("Home Assistant; WiZ, Hue, LIFX, IKEA, Tapo, Yeelight ve desteklediği diğer ışıkları bu uygulamaya bağlar. Önce ampulleri Home Assistant'a ekle.", "Home Assistant can connect WiZ, Hue, LIFX, IKEA, Tapo, Yeelight, and other supported lights to this app. Add your lights to Home Assistant first.", "Home Assistant permet de connecter WiZ, Hue, LIFX, IKEA, Tapo, Yeelight et d’autres lumières prises en charge. Ajoutez d’abord vos lumières à Home Assistant."),
    "Sunucu adresi": ("Sunucu adresi", "Server address", "Adresse du serveur"),
    "http://homeassistant.local:8123": ("http://homeassistant.local:8123", "http://homeassistant.local:8123", "http://homeassistant.local:8123"),
    "Erişim belirteci": ("Erişim belirteci", "Access token", "Jeton d’accès"),
    "Home Assistant profilinde Güvenlik bölümünden uzun ömürlü erişim belirteci oluştur.": ("Home Assistant profilindeki Güvenlik bölümünden uzun ömürlü erişim belirteci oluştur.", "Create a long-lived access token in the Security section of your Home Assistant profile.", "Créez un jeton d’accès longue durée dans la section Sécurité de votre profil Home Assistant."),
    "Bağlan ve ışıkları ekle": ("Bağlan ve ışıkları ekle", "Connect and add lights", "Connecter et ajouter les lumières"),
    "Home Assistant bağlantısını kaldır": ("Home Assistant bağlantısını kaldır", "Remove Home Assistant connection", "Supprimer la connexion Home Assistant"),
    "Desteklenen ışık özellikleri bu kartta görünür.": ("Desteklenen ışık özellikleri bu kartta görünür.", "Available light controls appear on each card.", "Les commandes disponibles apparaissent sur chaque carte."),
    "Bu ad bu Mac'te WiZ Kontrol için geçerlidir.": ("Bu ad bu Mac'te saklanır.", "This name is saved on this Mac.", "Ce nom est enregistré sur ce Mac."),
    "Ampul adı kaydedildi. Bu ad bu Mac'te WiZ Kontrol için geçerlidir.": ("Işık adı bu Mac'te kaydedildi.", "Light name saved on this Mac.", "Nom enregistré sur ce Mac."),
    "Anahtar 32 karakterlik onaltılık değer olmalı.": ("Anahtar 32 karakterlik onaltılık değer olmalı.", "The key must be 32 hexadecimal characters.", "La clé doit contenir 32 caractères hexadécimaux."),
    "İmzalı bağlantı anahtarı kaldırıldı.": ("İmzalı bağlantı anahtarı kaldırıldı.", "Signing key removed.", "Clé de signature supprimée."),
    "Bağlantı anahtarı güvenli şekilde kaydedildi.": ("Bağlantı anahtarı güvenli şekilde kaydedildi.", "Connection key saved securely.", "Clé enregistrée en toute sécurité."),
    "Anahtar kaydedilemedi: %@": ("Anahtar kaydedilemedi: %@", "Could not save key: %@", "Impossible d’enregistrer la clé : %@"),
    "Ampul bulunamadı.": ("Işık bulunamadı.", "No lights found.", "Aucune lumière trouvée."),
    "%d ampul bağlandı": ("%d ışık bağlandı", "%d lights connected", "%d lumières connectées"),
    "Dosyada udp_signing_key bulunamadı. WiZ uygulamasından yeni bir yerel entegrasyon dışa aktarımı al.": ("Dosyada udp_signing_key bulunamadı. WiZ uygulamasından yeni bir yerel entegrasyon dışa aktarımı al.", "No udp_signing_key found. Export a new local integration file from the WiZ app.", "La clé udp_signing_key est absente. Exportez un nouveau fichier d’intégration locale depuis l’application WiZ."),
    "Dosya okunamadı: %@": ("Dosya okunamadı: %@", "Could not read file: %@", "Impossible de lire le fichier : %@"),
    "WiZ ampul bulunamadı. Mac ve ampuller aynı Wi-Fi ağında olmalı.": ("WiZ ışığı bulunamadı. Mac ve ışıklar aynı Wi-Fi ağında olmalı.", "No WiZ lights found. Your Mac and lights must be on the same Wi-Fi network.", "Aucune lumière WiZ trouvée. Le Mac et les lumières doivent être sur le même réseau Wi-Fi."),
    "Ağ bağlantısı kurulamadı: %@": ("Ağ bağlantısı kurulamadı: %@", "Could not connect to the network: %@", "Connexion réseau impossible : %@"),
    "Ampul yanıt vermedi. Wi-Fi bağlantısını kontrol edip yeniden dene.": ("Işık yanıt vermedi. Wi-Fi bağlantısını kontrol edip yeniden dene.", "The light did not respond. Check Wi-Fi and try again.", "La lumière ne répond pas. Vérifiez le Wi-Fi et réessayez."),
    "Ampulden anlaşılmayan bir yanıt geldi.": ("Işıktan anlaşılmayan bir yanıt geldi.", "The light returned an unreadable response.", "La lumière a renvoyé une réponse illisible."),
    "WiZ bağlantı anahtarı geçersiz. Anahtar 32 karakterlik onaltılık bir değer olmalı.": ("WiZ bağlantı anahtarı geçersiz. Anahtar 32 karakterlik onaltılık bir değer olmalı.", "The WiZ key is invalid. It must be 32 hexadecimal characters.", "La clé WiZ est invalide. Elle doit contenir 32 caractères hexadécimaux."),
    "WiZ evin imzalı komut istiyor.": ("WiZ evin imzalı komut istiyor. Bağlantı ayarlarından WiZ dışa aktarım JSON dosyasını içe aktar.", "Your WiZ home requires signed commands. Import the WiZ export JSON in Connection Settings.", "Votre domicile WiZ exige des commandes signées. Importez le fichier JSON WiZ dans les réglages de connexion."),
    "http bağlantısında erişim belirteci şifrelenmeden gönderilir. Mümkünse https kullan.": ("http bağlantısında erişim belirteci şifrelenmeden gönderilir. Mümkünse https kullan.", "Over http the access token is sent unencrypted. Use https if you can.", "En http, le jeton d’accès est envoyé sans chiffrement. Utilisez https si possible."),
    "Durum bilinmiyor": ("Durum bilinmiyor", "State unknown", "État inconnu"),
    "bilinmiyor": ("bilinmiyor", "unknown", "inconnue"),
    "Aç": ("Aç", "On", "Allumer"),
    "Kapat": ("Kapat", "Off", "Éteindre"),
    "Parlaklık": ("Parlaklık", "Brightness", "Luminosité"),
    "Beyaz tonu": ("Beyaz tonu", "White temperature", "Température du blanc"),
    "Ampul adını düzenle": ("Işık adını düzenle", "Edit light name", "Modifier le nom de la lumière"),
    "WiZ ampul": ("WiZ ampul", "WiZ bulb", "Ampoule WiZ"),
    "WiZ şerit": ("WiZ şerit", "WiZ strip", "Ruban WiZ"),
    "Ampul komutu kabul etmedi.": ("Işık komutu kabul etmedi.", "The light did not accept the command.", "La lumière n’a pas accepté la commande."),
    "WiZ anahtarı reddedildi.": ("WiZ anahtarı reddedildi. WiZ uygulamasından güncel dışa aktarım JSON dosyasını alıp yeniden içe aktar.", "The WiZ key was rejected. Export a fresh JSON file from the WiZ app and import it again.", "La clé WiZ a été refusée. Exportez un nouveau fichier JSON depuis l’application WiZ et importez-le à nouveau."),
    "Home Assistant adresi http:// veya https:// ile başlamalı; kullanıcı adı, ? veya # içermemeli.": ("Home Assistant adresi http:// veya https:// ile başlamalı; kullanıcı adı, ? veya # içermemeli.", "The Home Assistant URL must start with http:// or https:// and must not contain a user name, ? or #.", "L’adresse Home Assistant doit commencer par http:// ou https:// et ne contenir ni nom d’utilisateur, ni ? ni #."),
    "Home Assistant anlaşılmayan bir yanıt verdi.": ("Home Assistant anlaşılmayan bir yanıt verdi.", "Home Assistant returned an unreadable response.", "Home Assistant a renvoyé une réponse illisible."),
    "Home Assistant erişim belirtecini reddetti. Ayarlar → Profil → Uzun ömürlü erişim belirteçleri bölümünü kontrol et.": ("Home Assistant erişim belirtecini reddetti. Ayarlar → Profil → Uzun ömürlü erişim belirteçleri bölümünü kontrol et.", "Home Assistant rejected the access token. Check Settings → Profile → Long-Lived Access Tokens.", "Home Assistant a refusé le jeton. Vérifiez Réglages → Profil → Jetons d’accès longue durée."),
    "Home Assistant: %@": ("Home Assistant: %@", "Home Assistant: %@", "Home Assistant : %@"),
    "Home Assistant sunucu adresini ve erişim belirtecini gir.": ("Home Assistant sunucu adresini ve erişim belirtecini gir.", "Enter the Home Assistant server address and access token.", "Saisissez l’adresse du serveur et le jeton d’accès Home Assistant."),
    "Home Assistant belirteci kaydedilemedi: %@": ("Home Assistant belirteci kaydedilemedi: %@", "Could not save the Home Assistant token: %@", "Impossible d’enregistrer le jeton Home Assistant : %@"),
    "WiZ yerel entegrasyon dosyasını seç": ("WiZ yerel entegrasyon dosyasını seç", "Select WiZ local integration file", "Sélectionner le fichier d’intégration locale WiZ"),
    "WiZ uygulamasından indirilen ev dışa aktarım JSON dosyasını seç.": ("WiZ uygulamasından indirilen ev dışa aktarım JSON dosyasını seç.", "Select the home export JSON downloaded from the WiZ app.", "Sélectionnez le fichier JSON exporté depuis l’application WiZ."),
]

public func L(_ key: String, _ language: AppLanguage) -> String { language.text(key) }
public func LF(_ key: String, _ language: AppLanguage, _ arguments: CVarArg...) -> String {
    String(format: language.text(key), locale: Locale(identifier: language.resolved.rawValue), arguments: arguments)
}
