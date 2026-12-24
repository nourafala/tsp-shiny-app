import numpy as np
import pandas as pd
import pytest

import test as tsp


@pytest.fixture
def small_coordinates():
    lat = np.array([48.8566, 51.5074, 52.5200, 48.2082, 50.1109, 47.3769])
    lon = np.array([2.3522, -0.1278, 13.4050, 16.3738, 8.6821, 8.5417])
    return lat, lon


def test_haversine_zero_distance():
    assert tsp.haversine(48.8566, 2.3522, 48.8566, 2.3522) == pytest.approx(0.0)


def test_haversine_known_distance():
    distance = tsp.haversine(48.8566, 2.3522, 51.5074, -0.1278)
    assert distance == pytest.approx(343.5, rel=0.01)


def test_calcul_distance_uses_matrix():
    matrice = np.array([
        [0.0, 3.0, 5.0],
        [3.0, 0.0, 4.0],
        [5.0, 4.0, 0.0],
    ])
    assert tsp.calcul_distance([0, 1, 2], matrice) == pytest.approx(7.0)


def test_calcul_distance_route_closed_circuit(small_coordinates):
    lat, lon = small_coordinates
    route = list(range(len(lat)))
    distance = tsp.calcul_distance_route(route, lat, lon)
    assert isinstance(distance, float)
    assert distance >= 0.0


def test_fermer_circuit_appends_start():
    assert tsp.fermer_circuit([2, 0, 1]) == [2, 0, 1, 2]


def test_fermer_circuit_does_not_duplicate_closed_route():
    assert tsp.fermer_circuit([2, 0, 1, 2]) == [2, 0, 1, 2]


def test_verifier_circuit_accepts_valid_route():
    assert tsp.verifier_circuit([0, 2, 1, 0], 3)


def test_verifier_circuit_rejects_missing_city():
    assert not tsp.verifier_circuit([0, 1, 0], 3)


def test_nearest_neighbor_is_valid(small_coordinates):
    lat, lon = small_coordinates
    route = tsp.nearest_neighbor(lat, lon)
    assert tsp.verifier_circuit(route, len(lat))


def test_nearest_neighbor_empty_and_single_city():
    assert tsp.nearest_neighbor(np.array([]), np.array([])) == []
    assert tsp.nearest_neighbor(np.array([48.0]), np.array([2.0])) == [0, 0]


def test_simulated_annealing_is_valid(small_coordinates):
    lat, lon = small_coordinates
    route = tsp.simulated_annealing(
        lat, lon, iterations=50, temperature=100.0, cooling_rate=0.95
    )
    assert tsp.verifier_circuit(route, len(lat))


def test_simulated_annealing_small_input():
    lat = np.array([48.8566, 51.5074])
    lon = np.array([2.3522, -0.1278])
    assert tsp.simulated_annealing(lat, lon) == [0, 1, 0]


def test_branch_and_bound_is_valid(small_coordinates):
    lat, lon = small_coordinates
    route = tsp.branch_and_bound(lat, lon)
    assert tsp.verifier_circuit(route, len(lat))


def test_branch_and_bound_rejects_dataset_over_limit():
    lat = np.arange(11, dtype=float)
    lon = np.arange(11, dtype=float)
    with pytest.raises(ValueError, match="Limite : 10 villes"):
        tsp.branch_and_bound(lat, lon)


def test_branch_and_bound_empty_and_single_city():
    assert tsp.branch_and_bound(np.array([]), np.array([])) == []
    assert tsp.branch_and_bound(np.array([48.0]), np.array([2.0])) == [0, 0]


def test_executer_rejects_world_branch_and_bound():
    df = pd.DataFrame({
        "city": ["A", "B"],
        "lat": [48.8566, 51.5074],
        "lon": [2.3522, -0.1278],
    })
    with pytest.raises(ValueError, match="dataset World"):
        tsp.executer_sur_dataframe(df, "World_Cities", "Branch and Bound")


def test_executer_rejects_unknown_algorithm(small_coordinates):
    lat, lon = small_coordinates
    df = pd.DataFrame({
        "city": [f"C{i}" for i in range(len(lat))],
        "lat": lat,
        "lon": lon,
    })
    with pytest.raises(ValueError, match="Algorithme inconnu"):
        tsp.executer_sur_dataframe(df, "UK_Cities", "Dijkstra")


def test_custom_route_rejects_invalid_coordinates():
    villes = pd.DataFrame({
        "city": ["A", "B"],
        "lat": [91.0, 45.0],
        "lon": [2.0, 3.0],
    })
    with pytest.raises(ValueError, match="Latitude invalide"):
        tsp.run_tsp_custom(villes, "Nearest Neighbor")
