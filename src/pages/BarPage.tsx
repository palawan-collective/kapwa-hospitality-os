import { Navigate } from 'react-router-dom';

/**
 * The standalone bar board is /service/bar (ServiceBoard — one rail for
 * online + POS orders, with source badges/filters). This legacy address
 * forwards there; the route guard in App.tsx still applies first.
 * DepartmentOrdersView remains in use inside StaffShell/Admin tabs.
 */
const BarPage = () => <Navigate to="/service/bar" replace />;

export default BarPage;
