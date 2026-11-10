import type { FastifyReply, FastifyRequest } from 'fastify';
import { IntegrationErrors } from './integration-errors';

export async function requireOwnerOrManager(
  request: FastifyRequest,
  _reply: FastifyReply,
): Promise<void> {
  const role = request.role;
  if (role !== 'owner' && role !== 'manager') {
    throw IntegrationErrors.forbiddenRole();
  }
}
