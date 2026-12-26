import { Navigate } from 'react-router-dom';

/**
 * The standalone kitchen board is /service/kitchen (ServiceBoard — one rail
 * for online + POS orders, with source badges/filters). This legacy address
 * forwards there; the route guard in App.tsx still applies first.
 * DepartmentOrdersView remains in use inside StaffShell/Admin tabs.
 */
const KitchenPage = () => <Navigate to="/service/kitchen" replace />;

export default KitchenPage;
