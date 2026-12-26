# Balíček pro vývojáře: auta a kód ke hře

Věci, které vznikly s Claude při vývoji hry pro děti v Godotu 4.8. Můžeš je použít ve vlastní hře, i v komerční (licence MIT, viz [LICENSE](LICENSE)).

![Přehled aut](obrazky/prehled.png)

## Jak to dát svému Claude

Pošli mu odkaz na tuto větev a napiš třeba: *„Přečti si README a použij odtud auta a poznámky v mém projektu v Unity.“*

Stažení jen této větve:

```
git clone --depth 1 --single-branch --branch pro-vyvojare https://github.com/radekvolsansky-create/grand-theft-svetla.git
```

## Co tu je

| Složka | Obsah |
|---|---|
| `auta/fbx`, `auta/glb` | 5 kreslených aut, 13 aut do provozu, 3 realistická auta (sedan, kabriolet, kupé) (i odlehčená, `_lehky`) |
| `generator_aut` | Python + Blender: auta vymodelovaná kódem podle fotek |
| `kod_godot/jizda` | fyzika auta, drift, nitro, tuning, závody, kamera, soupeři |
| `kod_godot/sit` | hraní po síti bez vlastního serveru (MQTT) a v místní síti |
| `kod_godot/aktualizace` | hra se sama aktualizuje ze souborů na GitHubu |
| `kod_godot/vzhled` | kreslený a realistický vzhled, den a noc |
| `mapy` | mapa města z OpenStreetMap, dělení mapy na kousky |

Kód je ukázka vytržená z větší hry. Sám o sobě se nespustí, slouží jako předloha.

## Modely v Unity

- Metry, +Z je dopředu, +Y nahoru, počátek na zemi uprostřed auta.
- Objekty: `karoserie`, `kolo_fl`, `kolo_fr`, `kolo_rl`, `kolo_rr` (počátek ve středu kola, hodí se k WheelCollideru), případně `strecha` a `spz`. Kabriolet se otevře skrytím objektu `strecha`.
- Lak je u realistických aut materiál `paint`. Barvy jsou v materiálech, textury žádné nejsou.
- Skla (`glass`, `glassd`, `lens`, `redlens`) po importu zkontroluj, mají být průhledná.
- Trojúhelníky: kreslená auta 6–15 tisíc, realistická asi 300 tisíc, `_lehky` asi 90 tisíc. Pro mobil i odlehčenou verzi ještě zjednoduš a přidej LOD.
- V samotném Unity jsme modely nezkoušeli. FBX jsme ověřili zpětným načtením v Blenderu.
- Loga výrobců chybí záměrně a značky (SPZ) jsou vymyšlené.

## Generátor realistických aut

Potřebuje `pip install bpy triangle shapely scipy trimesh`. Cesty ve skriptech (`/home/claude/...`) si uprav a obrázek oblohy si dodej vlastní (HDR z Poly Haven).

1. `shape.py` / `shape_e46.py` / `shape_gt.py`: tvar celé karoserie jako jedna matematická plocha. Tady se mění obrys, střecha a prolisy.
2. `build.py`: nástroje na vyřezání dílů karoserie se skutečnými spárami.
3. `car.py` / `car_e46.py` / `car_gt.py`: díly, světla, maska, interiér, kola. Proměnná `Q` určuje hustotu sítě (větší = méně trojúhelníků).
4. `scene.py` / `scene_e46.py`: náhledy v Cycles.
5. `export.py`: GLB.

`kreslena_auta.py` dělá kreslená auta z obrysu, půdorysu a řezu.

**Co se osvědčilo**

- Fotky zepředu, zezadu, z boku a detail světel a kol. S víc fotkami vyšlo auto rychleji a přesněji.
- Po každé změně vyrenderovat náhled ze stejných úhlů jako fotky a porovnat.
- Kolem každé ostré hrany vést několik čar sítě, jinak jsou odrazy zubaté.
- Plochy musí být otočené ven, jinak v enginu zmizí (u nás pneumatiky).

## Poznámky z vývoje

- **Fyzika:** nízké těžiště a omezený náklon, jinak se auto v zatáčce převrátí. Drift funguje líp jako pomocník pro hráče než jako čistá simulace.
- **Výkon na telefonu:** nejdřív spojit díly auta do jedné sítě, pak omezit stíny a dohled. Vzdálené postavy a zvířata uspat.
- **Velká mapa:** rozdělit na kousky a načítat kolem hráče na pozadí.
- **Síť:** veřejné MQTT servery stačí na hru s kamarády. V `net.gd` si nastav vlastní název místnosti (`OPEN`).
- **Aktualizace:** soubor na GitHubu smí mít nejvýš 100 MB, větší balík rozděl. Po stažení zkontroluj SHA-256.

## Licence cizích dat

- Mapy vyrobené z OpenStreetMap podléhají licenci **ODbL**: ve hře uveď „© přispěvatelé OpenStreetMap“.
- Hudba, hlasy a postavy tu nejsou, licence na ně nedovolují další šíření.
- Názvy a tvary skutečných aut patří výrobcům. MIT se týká jen našich souborů, práva k designu ani ochranným známkám nedává.
