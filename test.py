
# -*- coding: utf-8 -*-

"""
Projet TSP
Algorithmes :
1. Nearest Neighbor
2. Simulated Annealing
3. Branch and Bound

Compatible avec app.R + reticulate.
Les resultats sont sauvegardes dans resultats/.

REGLE :
- Nearest Neighbor : toutes les villes du dataset.
- Simulated Annealing : toutes les villes du dataset.
- Branch and Bound : 10 villes pour UK ; non execute sur World complet.
"""

import os
import time
import math
import random
from io import StringIO

import pandas as pd
import numpy as np
from scipy.spatial import cKDTree


# =====================================================
# 0. CONFIGURATION
# =====================================================

DOSSIER_PROJET = os.path.dirname(os.path.abspath(__file__))

DOSSIER_RESULTATS = os.path.join(
    DOSSIER_PROJET, "resultats"
)

os.makedirs(DOSSIER_RESULTATS, exist_ok=True)

ALGORITHMES = [
    "Nearest Neighbor",
    "Simulated Annealing",
    "Branch and Bound"
]

MAX_BB_CITIES = 10

random.seed(42)
np.random.seed(42)


# =====================================================
# 1. CHARGEMENT DES DATASETS
# =====================================================

def charger_uk():

    chemin = os.path.join(
        DOSSIER_PROJET, "UK_Cities.csv"
    )

    if not os.path.isfile(chemin):
        raise FileNotFoundError(
            f"Fichier introuvable : {chemin}"
        )

    with open(chemin, "r", encoding="utf-8-sig") as fichier:

        lignes = [
            ligne.strip().strip('"')
            for ligne in fichier
            if ligne.strip()
        ]

    df = pd.read_csv(
        StringIO("\n".join(lignes))
    )

    df.columns = df.columns.str.strip()

    df = df.rename(columns={
        "City": "city",
        "Latitude": "lat",
        "Longitude": "lon"
    })

    colonnes = ["city", "lat", "lon"]

    if not all(col in df.columns for col in colonnes):
        raise ValueError(
            f"Colonnes attendues : {colonnes}"
        )

    df["city"] = df["city"].astype(str).str.strip()

    df["lat"] = pd.to_numeric(
        df["lat"], errors="coerce"
    )

    df["lon"] = pd.to_numeric(
        df["lon"], errors="coerce"
    )

    df = df.dropna(
        subset=["city", "lat", "lon"]
    )

    df = df[
        df["lat"].between(-90, 90)
        & df["lon"].between(-180, 180)
        & (df["city"] != "")
    ]

    df = df.drop_duplicates(
        subset=["city", "lat", "lon"]
    )

    df = df.reset_index(drop=True)

    if len(df) < 2:
        raise ValueError(
            "Le dataset UK doit contenir au moins 2 villes."
        )

    return df[["city", "lat", "lon"]]


def charger_world():

    chemin = os.path.join(DOSSIER_PROJET, "worldcities.csv")

    if not os.path.isfile(chemin):
        chemin_alternatif = os.path.join(
            DOSSIER_PROJET, "worldcities(1).csv"
        )
        if os.path.isfile(chemin_alternatif):
            chemin = chemin_alternatif
        else:
            raise FileNotFoundError(
                "Fichier World introuvable : worldcities.csv "
                "ou worldcities(1).csv"
            )

    df = pd.read_csv(
        chemin,
        encoding="utf-8-sig"
    )

    df.columns = df.columns.str.strip()

    colonnes = ["city", "lat", "lon"]

    if not all(col in df.columns for col in colonnes):
        raise ValueError(
            f"Colonnes attendues : {colonnes}"
        )

    df["city"] = df["city"].astype(str).str.strip()

    df["lat"] = pd.to_numeric(
        df["lat"], errors="coerce"
    )

    df["lon"] = pd.to_numeric(
        df["lon"], errors="coerce"
    )

    df = df.dropna(
        subset=["city", "lat", "lon"]
    )

    df = df[
        df["lat"].between(-90, 90)
        & df["lon"].between(-180, 180)
        & (df["city"] != "")
    ]

    # Garder toutes les villes valides.
    df = df.drop_duplicates(
        subset=["city", "lat", "lon"]
    )

    df = df.reset_index(drop=True)

    if len(df) < 2:
        raise ValueError(
            "Le dataset World ne contient pas assez de villes."
        )

    return df[["city", "lat", "lon"]]


def preparation_donnees(nom_dataset):

    if nom_dataset == "UK_Cities":
        df = charger_uk()

    elif nom_dataset == "World_Cities":
        df = charger_world()

    else:
        raise ValueError(
            "Dataset inconnu : choisir UK_Cities ou World_Cities."
        )

    chemin_sortie = os.path.join(
        DOSSIER_RESULTATS,
        f"{nom_dataset}_prepare.csv"
    )

    df.to_csv(
        chemin_sortie,
        index=False,
        encoding="utf-8"
    )

    return df


# =====================================================
# 2. DISTANCE HAVERSINE
# =====================================================

def haversine(lat1, lon1, lat2, lon2):

    R = 6371.0

    lat1 = np.radians(lat1)
    lon1 = np.radians(lon1)

    lat2 = np.radians(lat2)
    lon2 = np.radians(lon2)

    dlat = lat2 - lat1
    dlon = lon2 - lon1

    a = (
        np.sin(dlat / 2) ** 2
        + np.cos(lat1)
        * np.cos(lat2)
        * np.sin(dlon / 2) ** 2
    )

    a = np.clip(a, 0, 1)

    return 2 * R * np.arcsin(np.sqrt(a))


def fermer_circuit(route):

    route = list(route)

    if route and route[0] != route[-1]:
        route.append(route[0])

    return route


def calcul_distance(circuit, matrice):

    return float(sum(
        matrice[circuit[i], circuit[i + 1]]
        for i in range(len(circuit) - 1)
    ))


def calcul_distance_route(route, lat, lon):

    route = np.asarray(route)

    prochaine = np.roll(route, -1)

    distances = haversine(
        lat[route],
        lon[route],
        lat[prochaine],
        lon[prochaine]
    )

    return float(np.sum(distances))


# =====================================================
# 3. NEAREST NEIGHBOR
# =====================================================

def nearest_neighbor(lat, lon):

    n = len(lat)

    if n == 0:
        return []

    if n == 1:
        return [0, 0]

    # Conversion des coordonnees geographiques en 3D.
    lat_rad = np.radians(lat)
    lon_rad = np.radians(lon)

    xyz = np.column_stack((
        np.cos(lat_rad) * np.cos(lon_rad),
        np.cos(lat_rad) * np.sin(lon_rad),
        np.sin(lat_rad)
    ))

    # Arbre spatial pour rechercher rapidement les villes proches.
    arbre = cKDTree(xyz)

    visites = np.zeros(n, dtype=bool)

    route = [0]

    visites[0] = True

    actuelle = 0

    while len(route) < n:

        k = min(16, n)

        while True:

            _, indices = arbre.query(
                xyz[actuelle],
                k=k
            )

            indices = np.atleast_1d(indices)

            candidates = [
                int(i)
                for i in indices
                if not visites[int(i)]
            ]

            if candidates:
                prochaine = candidates[0]
                break

            k = min(k * 2, n)

        route.append(prochaine)

        visites[prochaine] = True

        actuelle = prochaine

    return fermer_circuit(route)


# =====================================================
# 4. SIMULATED ANNEALING
# =====================================================

def simulated_annealing(
    lat,
    lon,
    iterations=None,
    temperature=1000.0,
    cooling_rate=0.995
):

    n = len(lat)

    if n <= 2:
        return fermer_circuit(list(range(n)))

    # Nombre d'iterations adapte a la taille du dataset.
    if iterations is None:

        if n <= 500:
            iterations = 12000
        else:
            iterations = 2000

    # Solution initiale obtenue avec Nearest Neighbor.
    route = nearest_neighbor(lat, lon)

    # Retirer la ville finale car le circuit sera ferme a la fin.
    route = route[:-1]

    courant = route[:]
    meilleur = route[:]

    cout = calcul_distance_route(
        courant, lat, lon
    )

    meilleur_cout = cout

    temperature_actuelle = temperature

    for iteration in range(iterations):

        # Choisir deux positions pour effectuer une inversion 2-opt.
        i = random.randint(1, n - 2)

        # Limiter la longueur de l'inversion pour les grands datasets.
        longueur_max = min(n - 1, 1000)

        j_max = min(n - 1, i + longueur_max)

        j = random.randint(i + 1, j_max)

        a = courant[i - 1]
        b = courant[i]

        c = courant[j]
        d = courant[(j + 1) % n]

        ancienne_distance = (
            haversine(lat[a], lon[a], lat[b], lon[b])
            + haversine(lat[c], lon[c], lat[d], lon[d])
        )

        nouvelle_distance = (
            haversine(lat[a], lon[a], lat[c], lon[c])
            + haversine(lat[b], lon[b], lat[d], lon[d])
        )

        delta = float(
            nouvelle_distance - ancienne_distance
        )

        if (
            delta < 0
            or random.random() < math.exp(
                -delta / max(temperature_actuelle, 1e-12)
            )
        ):

            # Accepter le nouveau mouvement.
            courant[i:j + 1] = reversed(
                courant[i:j + 1]
            )

            cout += delta

            if cout < meilleur_cout:

                meilleur = courant[:]
                meilleur_cout = cout

        temperature_actuelle *= cooling_rate

    return fermer_circuit(meilleur)


# =====================================================
# 5. BRANCH AND BOUND
# =====================================================

def branch_and_bound(lat, lon):

    n = len(lat)

    if n > MAX_BB_CITIES:

        raise ValueError(
            f"Branch and Bound ne peut pas traiter "
            f"{n} villes dans cette version. "
            f"Limite : {MAX_BB_CITIES} villes. "
            "Utiliser Nearest Neighbor ou Simulated Annealing "
            "pour le dataset complet."
        )

    if n <= 1:
        return list(range(n)) + ([0] if n == 1 else [])

    # Matrice des distances uniquement pour les petits datasets.
    matrice = haversine(
        lat[:, None],
        lon[:, None],
        lat[None, :],
        lon[None, :]
    )

    # Solution initiale.
    route_initiale = nearest_neighbor(lat, lon)

    route_initiale = route_initiale[:-1]

    meilleure_route = route_initiale[:]

    meilleur_cout = calcul_distance(
        fermer_circuit(meilleure_route),
        matrice
    )

    def mst_cost(vertices):

        if len(vertices) <= 1:
            return 0.0

        non_visites = set(vertices)

        depart = next(iter(non_visites))

        non_visites.remove(depart)

        total = 0.0

        visites = {depart}

        while non_visites:

            meilleur = float("inf")
            prochaine = None

            for u in visites:

                for v in non_visites:

                    if matrice[u, v] < meilleur:

                        meilleur = matrice[u, v]
                        prochaine = v

            total += meilleur

            visites.add(prochaine)
            non_visites.remove(prochaine)

        return total

    def recherche(actuelle, route, non_visites, cout):

        nonlocal meilleure_route, meilleur_cout

        if not non_visites:

            cout_total = cout + matrice[actuelle, 0]

            if cout_total < meilleur_cout:

                meilleur_cout = cout_total
                meilleure_route = route[:]

            return

        # Borne inferieure basee sur MST.
        borne = (
            cout
            + mst_cost(non_visites)
            + min(matrice[actuelle, v] for v in non_visites)
            + min(matrice[v, 0] for v in non_visites)
        )

        if borne >= meilleur_cout:
            return

        candidates = sorted(
            non_visites,
            key=lambda v: matrice[actuelle, v]
        )

        for prochaine in candidates:

            nouveau_cout = (
                cout + matrice[actuelle, prochaine]
            )

            if nouveau_cout >= meilleur_cout:
                continue

            nouveau_non_visites = (
                non_visites - {prochaine}
            )

            recherche(
                prochaine,
                route + [prochaine],
                nouveau_non_visites,
                nouveau_cout
            )

    recherche(
        0,
        [0],
        set(range(1, n)),
        0.0
    )

    return fermer_circuit(meilleure_route)


# =====================================================
# 6. VALIDATION DU CIRCUIT
# =====================================================

def verifier_circuit(circuit, nombre_villes):

    if nombre_villes == 0:
        return len(circuit) == 0

    return (
        len(circuit) == nombre_villes + 1
        and circuit[0] == circuit[-1]
        and set(circuit[:-1]) == set(range(nombre_villes))
    )


# =====================================================
# 7. EXECUTION D'UN ALGORITHME
# =====================================================

def executer_sur_dataframe(df, nom_dataset, nom_algorithme):

    if len(df) < 2:
        raise ValueError(
            "Il faut au moins deux villes."
        )

    # UK : Branch and Bound exact sur les 10 premieres villes.
    # World : Branch and Bound exact sur ~41 000 villes impraticable.
    # NN et SA utilisent toutes les villes des deux datasets.
    if nom_algorithme == "Branch and Bound":
        if nom_dataset == "World_Cities":
            raise ValueError(
                "Non execute : Branch and Bound exact sur les ~41 000 villes "
                "du dataset World est computationnellement impraticable."
            )
        if len(df) < 10:
            raise ValueError(
                "Branch and Bound nécessite 10 villes. "
                f"Le dataset n'en contient que {len(df)}."
            )
        df_calcul = df.iloc[:10].copy().reset_index(drop=True)
    else:
        df_calcul = df.copy().reset_index(drop=True)

    lat = df_calcul["lat"].to_numpy(dtype=float)
    lon = df_calcul["lon"].to_numpy(dtype=float)

    fonctions = {
        "Nearest Neighbor": lambda: nearest_neighbor(lat, lon),

        "Simulated Annealing": lambda: simulated_annealing(lat, lon),

        "Branch and Bound": lambda: branch_and_bound(lat, lon)
    }

    if nom_algorithme not in fonctions:
        raise ValueError(
            f"Algorithme inconnu : {nom_algorithme}. "
            f"Choix possibles : {ALGORITHMES}"
        )

    debut = time.perf_counter()

    circuit = fonctions[nom_algorithme]()

    temps_execution = time.perf_counter() - debut

    distance = calcul_distance_route(
        circuit[:-1], lat, lon
    )

    valide = verifier_circuit(
        circuit, len(df_calcul)
    )

    if not valide:
        raise RuntimeError(
            "Le circuit obtenu est invalide."
        )

    resultat = {
        "dataset": str(nom_dataset),
        "algorithm": str(nom_algorithme),
        "distance": float(distance),
        "execution_time": float(temps_execution),
        "route_names": [
            str(df_calcul.iloc[i]["city"]) for i in circuit
        ],
        "route_latitudes": [
            float(df_calcul.iloc[i]["lat"]) for i in circuit
        ],
        "route_longitudes": [
            float(df_calcul.iloc[i]["lon"]) for i in circuit
        ],
        "valid": bool(valide),
        "number_cities": int(len(df_calcul))
    }

    nom_fichier = (
        f"resultat_{nom_dataset}_"
        f"{nom_algorithme.replace(' ', '_')}.csv"
    )

    chemin = os.path.join(
        DOSSIER_RESULTATS,
        nom_fichier
    )

    pd.DataFrame([{
        "dataset": nom_dataset,
        "algorithm": nom_algorithme,
        "distance_km": distance,
        "execution_time_s": temps_execution,
        "valid": valide,
        "number_cities": int(len(df_calcul))
    }]).to_csv(
        chemin,
        index=False,
        encoding="utf-8"
    )

    return resultat


def run_tsp(nom_dataset, nom_algorithme, afficher=False):

    df = preparation_donnees(nom_dataset)

    resultat = executer_sur_dataframe(
        df,
        nom_dataset,
        nom_algorithme
    )

    if afficher:
        print("\nAlgorithme :", nom_algorithme)
        print("Dataset :", nom_dataset)
        print("Nombre de villes utilisées :", resultat["number_cities"])
        print("Distance :", round(resultat["distance"], 2), "km")
        print("Temps :", round(resultat["execution_time"], 4), "s")
        print("Circuit valide :", resultat["valid"])

    return resultat


# =====================================================
# 8. COMPARAISON DES ALGORITHMES
# =====================================================

def comparer_algorithmes(nom_dataset, afficher=True):

    df = preparation_donnees(nom_dataset)

    resultats = []

    print("\n===================================")
    print("COMPARAISON :", nom_dataset)
    print("Nombre de villes :", len(df))
    print("===================================")

    for algorithme in ALGORITHMES:

        print("\nExecution :", algorithme)

        try:

            resultat = executer_sur_dataframe(
                df,
                nom_dataset,
                algorithme
            )

            resultats.append({
                "algorithm": algorithme,
                "distance": resultat["distance"],
                "execution_time": resultat["execution_time"],
                "valid": resultat["valid"],
                "number_cities": resultat["number_cities"],
                "status": f"Terminé ({resultat['number_cities']} villes)"
            })

            print("Distance :", round(resultat["distance"], 2), "km")
            print("Temps :", round(resultat["execution_time"], 4), "s")

        except ValueError as erreur:

            resultats.append({
                "algorithm": algorithme,
                "distance": None,
                "execution_time": None,
                "valid": False,
                "number_cities": 0,
                "status": str(erreur)
            })

            print("Non execute :", erreur)

    tableau = pd.DataFrame(resultats)

    chemin = os.path.join(
        DOSSIER_RESULTATS,
        f"comparaison_{nom_dataset}.csv"
    )

    tableau.to_csv(
        chemin,
        index=False,
        encoding="utf-8"
    )

    if afficher:

        print("\n========== RESULTATS ==========")

        print(
            tableau.to_string(index=False)
        )

        print("\nFichier sauvegarde :", chemin)

    return resultats


# =====================================================
# 9. TRAJET PERSONNALISE
# =====================================================

def run_tsp_custom(villes, nom_algorithme, afficher=False):

    if isinstance(villes, pd.DataFrame):
        df = villes.copy()
    else:
        df = pd.DataFrame(villes)

    df = df.rename(columns={
        "Ville": "city",
        "Latitude": "lat",
        "Longitude": "lon",
        "name": "city",
        "latitude": "lat",
        "longitude": "lon"
    })

    colonnes = ["city", "lat", "lon"]

    if not all(col in df.columns for col in colonnes):
        raise ValueError(
            "Les donnees doivent contenir city, lat et lon."
        )

    df = df[colonnes].copy()

    df["city"] = df["city"].astype(str).str.strip()

    df["lat"] = pd.to_numeric(
        df["lat"], errors="coerce"
    )

    df["lon"] = pd.to_numeric(
        df["lon"], errors="coerce"
    )

    if df.isna().any().any():
        raise ValueError(
            "Les noms ou coordonnees des villes sont invalides."
        )

    if not df["lat"].between(-90, 90).all():
        raise ValueError("Latitude invalide.")

    if not df["lon"].between(-180, 180).all():
        raise ValueError("Longitude invalide.")

    if len(df) < 2:
        raise ValueError(
            "Il faut au moins deux villes."
        )

    df = df.reset_index(drop=True)

    resultat = executer_sur_dataframe(
        df,
        "Trajet personnalise",
        nom_algorithme
    )

    if afficher:
        print(resultat)

    return resultat


# =====================================================
# 10. TEST DU PROGRAMME
# =====================================================

if __name__ == "__main__":

    print("====================================")
    print("          PROJET TSP")
    print("====================================")

    print("\n1. DATASET UK")

    uk_df = preparation_donnees("UK_Cities")

    print("Nombre de villes UK :", len(uk_df))

    comparer_algorithmes("UK_Cities")

    print("\n2. DATASET WORLD")

    world_df = preparation_donnees("World_Cities")

    print("Nombre total de villes World :", len(world_df))

    comparer_algorithmes("World_Cities")

    print("\n====================================")
    print("          FIN DU PROGRAMME")
    print("====================================")
