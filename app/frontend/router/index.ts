import { createRouter, createWebHistory } from 'vue-router'
import { useAuthStore } from '../stores/auth'
import LoginView from '../views/LoginView.vue'
import StubView from '../views/StubView.vue'
import TypesList from '../views/types/TypesList.vue'
import TypeShow from '../views/types/TypeShow.vue'
import TypeForm from '../views/types/TypeForm.vue'
import WithdrawalsList from '../views/withdrawals/WithdrawalsList.vue'
import WithdrawalsAll from '../views/withdrawals/WithdrawalsAll.vue'
import WithdrawalsArchive from '../views/withdrawals/WithdrawalsArchive.vue'
import WithdrawalShow from '../views/withdrawals/WithdrawalShow.vue'
import WithdrawalForm from '../views/withdrawals/WithdrawalForm.vue'
import UsersList from '../views/users/UsersList.vue'
import UserShow from '../views/users/UserShow.vue'
import UserForm from '../views/users/UserForm.vue'
import ApiTokensView from '../views/ApiTokensView.vue'
import AccountsList from '../views/accounts/AccountsList.vue'
import AccountForm from '../views/accounts/AccountForm.vue'
import AccountMovements from '../views/accounts/AccountMovements.vue'
import TransfersList from '../views/transfers/TransfersList.vue'
import TransferForm from '../views/transfers/TransferForm.vue'
import OperationsList from '../views/operations/OperationsList.vue'
import OperationShow from '../views/operations/OperationShow.vue'
import OperationForm from '../views/operations/OperationForm.vue'
import ImportView from '../views/operations/ImportView.vue'
import MonthView from '../views/operations/MonthView.vue'
import YearView from '../views/operations/YearView.vue'
import ForecastView from '../views/ForecastView.vue'
import HomeView from '../views/HomeView.vue'

export function handleLogout() {
  const auth = useAuthStore()
  auth.clearToken()
  if ((window as any).AUTHELIA_ENABLED) {
    window.location.href = `/authelia/logout?rd=${encodeURIComponent(window.location.origin + '/')}`
    return false
  }
  sessionStorage.setItem('explicit_logout', '1')
  return '/login'
}

// Rewrite legacy hash URLs (/#/path) to clean paths before the router reads the location
const legacyHash = window.location.hash
if (legacyHash.startsWith('#/')) {
  try {
    const clean = new URL(legacyHash.slice(1), window.location.href)
    if (clean.origin === window.location.origin) {
      window.history.replaceState(null, '', clean.pathname + clean.search + clean.hash)
    }
  } catch {
    // ignore malformed legacy hash
  }
}

export const router = createRouter({
  history: createWebHistory(),
  routes: [
    { path: '/login', component: LoginView },
    { path: '/logout', component: LoginView, beforeEnter: handleLogout },

    { path: '/', component: HomeView },
    { path: '/forecast', name: 'forecast', component: ForecastView },
    { path: '/operations', component: OperationsList },
    { path: '/operations/new', name: 'operations-new', component: OperationForm },
    { path: '/operations/import', component: ImportView },
    { path: '/operations/year/:year', component: YearView },
    { path: '/operations/:year(\\d{4})/:month(\\d{1,2})', component: MonthView },
    { path: '/operations/:id/edit', component: OperationForm },
    { path: '/operations/:id', component: OperationShow },

    { path: '/types', component: TypesList },
    { path: '/types/new', component: TypeForm },
    { path: '/types/:id/edit', component: TypeForm },
    { path: '/types/:id', component: TypeShow },

    { path: '/users', component: UsersList },
    { path: '/users/new', component: UserForm },
    { path: '/users/:id/edit', component: UserForm },
    { path: '/users/:id', component: UserShow },

    { path: '/api-tokens', component: ApiTokensView },

    { path: '/accounts', component: AccountsList },
    { path: '/accounts/new', component: AccountForm },
    { path: '/accounts/:id/edit', component: AccountForm },
    { path: '/accounts/:id', component: AccountMovements },

    { path: '/transfers', component: TransfersList },
    { path: '/transfers/new', component: TransferForm },
    { path: '/transfers/:id/edit', component: TransferForm },

    { path: '/withdrawals', component: WithdrawalsList },
    { path: '/withdrawals/all', component: WithdrawalsAll },
    { path: '/withdrawals/archive', component: WithdrawalsArchive },
    { path: '/withdrawals/new', component: WithdrawalForm },
    { path: '/withdrawals/:id/edit', component: WithdrawalForm },
    { path: '/withdrawals/:id', component: WithdrawalShow },
  ],
})

router.beforeEach(async (to) => {
  const auth = useAuthStore()
  if (to.path !== '/login' && !(await auth.checkAnonymous())) {
    return '/login'
  }
  // token management requires a logged-in user, not anonymous mode
  if (to.path === '/api-tokens' && !auth.currentUser) {
    return '/'
  }
})
