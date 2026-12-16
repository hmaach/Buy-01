import { inject } from '@angular/core';
import { Router, CanActivateFn } from '@angular/router';
import { AuthService } from '../services/auth.service';
import { Role } from '../../models/user.model';

export const roleGuard = (allowedRoles: Role[]): CanActivateFn => {
  return (route, state) => {
    const authService = inject(AuthService);
    const router = inject(Router);

    if (!authService.isAuthenticated) {
      return router.createUrlTree(['/login']);
    }

    const userRole = authService.getUserRole() as Role | null;

    if (!userRole) {
      return router.createUrlTree(['/login']);
    }

    if (allowedRoles.includes(userRole)) {
      return true;
    }

    return router.createUrlTree(['/']);
  };
};
