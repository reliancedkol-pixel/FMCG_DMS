import { MapContainer, TileLayer, CircleMarker, Popup, Polyline } from 'react-leaflet';
import type { LatLngExpression } from 'leaflet';
import 'leaflet/dist/leaflet.css';

type Point = { id: string; name: string; latitude: number; longitude: number; subtitle?: string };

export default function MapPanel({ points, height = 340 }: { points: Point[]; height?: number }) {
  const valid = points.filter((p) => Number.isFinite(Number(p.latitude)) && Number.isFinite(Number(p.longitude)) && Number(p.latitude) !== 0 && Number(p.longitude) !== 0);
  const center: LatLngExpression = valid.length ? [valid[0].latitude, valid[0].longitude] : [22.5726, 88.3639];
  return <div className="map-panel" style={{ height }}>
    <MapContainer center={center} zoom={valid.length > 1 ? 11 : 6} scrollWheelZoom={false} style={{ height: '100%', width: '100%' }}>
      <TileLayer attribution='&copy; <a href="https://www.openstreetmap.org/copyright">OpenStreetMap</a>' url="https://{s}.tile.openstreetmap.org/{z}/{x}/{y}.png" />
      {valid.length > 1 && <Polyline positions={valid.map((p) => [p.latitude, p.longitude] as LatLngExpression)} pathOptions={{ color: '#2876d7', weight: 3, opacity: .75, dashArray: '7 7' }} />}
      {valid.map((p, i) => <CircleMarker key={p.id} center={[p.latitude, p.longitude]} radius={8} pathOptions={{ color: '#fff', weight: 2, fillColor: i === 0 ? '#e89b26' : '#2876d7', fillOpacity: 1 }}><Popup><strong>{p.name}</strong>{p.subtitle && <div>{p.subtitle}</div>}</Popup></CircleMarker>)}
    </MapContainer>
    {valid.length === 0 && <div className="map-empty-overlay">Add outlet GPS coordinates to see mapping.</div>}
  </div>;
}
